# 開發

> 怎麼在本機跑起來、跑哪些檢查、CI 做什麼、怎麼發版。寫程式的規則在 [conventions.md](conventions.md)。

## 環境

| 需要什麼 | 版本 | 用在哪裡 |
| --- | --- | --- |
| Flutter（Dart 跟著它） | Flutter 3.47.5 | App、`packages/`、`modules/`、`infrastructure/`、`tooling/` 的建置與測試；純 Dart 套件在 CI 用 Dart 3.13.4 |
| Android SDK 與 JDK 17 | compileSdk 36.1、targetSdk 36、minSdk 24 | Android 建置與 Kotlin 單元測試 |
| PowerShell 7（`pwsh`） | 7 以上 | `tooling/run-host-checks.ps1`：一次跑每個模組的 pub get、格式、analyze、測試與覆蓋率；CI 的 `dart`、`flutter-modules`、`flutter-app` 工作也用它 |
| Python 3 | 3（CI 用 ubuntu-latest 內建的），只用標準程式庫；`subset_fonts.py` 另需 `fontTools` | 文件檢查 `tooling/docs/`、變異測試 `tooling/mutation/`、開源授權聲明 `tool/google_notices.py`、`tool/notice_files.py`，以及下面「工具」表裡的 Python 腳本 |

- 硬體：記憶體 8 GB 以上（Android 建置時 Gradle 最多用 3 GB heap、Kotlin 編譯器另一份；實測 Kotlin 測試加 Lint 與 release 的 R8 在 2 GB 也能完成，Gradle 行程最高約 1.9 GB）。記憶體較少時在 `~/.gradle/gradle.properties` 寫 `org.gradle.jvmargs=-Xmx2G -XX:MaxMetaspaceSize=1G`，它優先於專案的設定。磁碟至少留 15 GB 給 Flutter、Android SDK、Gradle 快取與建置輸出。
- 每個模組各有 `pubspec.lock`，一律 `pub get --enforce-lockfile`；Android 的相依由 Gradle lockfile 鎖住（`Gradle locks` 工作流程產生）。
- 沒有 Flutter 時：把分支推到 `tools/<名稱>`，`Flutter tools` 工作流程會更新 lockfile 並排版到 `tools/<名稱>-done`。

## 快速上手

clone 之後依序：

1. 裝好上表的 Flutter、Android SDK 與 JDK 17、Python 3（要跑全部模組的檢查再裝 PowerShell 7）。
2. `cd apps/expense_tracker && flutter pub get --enforce-lockfile`（同時寫好 `android/local.properties`）。
3. `flutter test --exclude-tags timing`：App 的測試（CI 的跑法）。
4. 在根目錄 `python3 tooling/docs/check_docs.py` 與 `(cd tooling/rules && dart run bin/check.dart)`：文件與架構規則。
5. Android：`flutter build apk --debug --flavor sideload` 會產生 `gradlew`；之後 `cd android && ./gradlew :app:testSideloadDebugUnitTest :app:lintSideloadDebug`（Kotlin 測試與 Lint）。

## 常用指令

在 `apps/expense_tracker` 下：

| 做什麼 | 指令 |
| --- | --- |
| 全部測試 | `flutter test`（計時關卡也一起跑；電腦忙時它們印出「INCONCLUSIVE」：在 CI（有 `CI` 環境變數）上算失敗，本機標成略過；`tooling/run-host-checks.ps1` 最後一行列出每個套件略過幾個，不會算通過） |
| 計時以外的測試（CI 的跑法） | `flutter test --exclude-tags timing` |
| 只跑計時關卡（CI 的跑法：一次一個檔案、不收集覆蓋率；超過門檻只重新量測一次（不重跑整個測試，正確性檢查失敗就直接失敗），連續兩次超標才失敗，量測輸出存在 `build/timing.txt`，CI 留成 `timing` artifact） | `flutter test --tags timing --concurrency=1` |
| 只看規則 | `flutter test test/rules`；`tooling/architecture_checks` 與 `tooling/rules` 裡的 `dart test`；根目錄的 `dart run tooling/rules/bin/check.dart`（架構規則與基線） |
| 只看版面 | `flutter test test/rules/layout_common_test.dart`（深色與 200% 在 `layout_common_dark_test.dart`） |
| 快速迴圈（略過固定種子的隨機測試，CI 照跑） | `flutter test --exclude-tags timing,fuzz` |
| 分析與排版 | `flutter analyze`、`dart format lib test` |
| 網頁預覽 | `flutter run -d chrome -t lib/main_preview.dart` |
| 截圖 | `flutter test tool/screenshots`（`SHOTS_ONLY=頁名,頁名` 只拍幾頁，`SHOTS_TEXT=200` 用 Android 最大字級），存到 `build/screenshots` |
| 效能基準（需要時才跑） | `BENCH=1 flutter test test/perf/`：10 萬筆的寫入與開帳本、帳本運算、首頁一幀；`scale_300k_bench_test.dart` 量 30 萬筆的備份、還原、開帳本、清掉舊版留下的分錄、匯出與匯入時主執行緒最久被占住多久（約 5 分鐘）；儲存層 `BENCH=1 dart test test/paged_read_save_bench_test.dart` 量備份分頁讀取中存一筆的延遲（數字與量法見 `test/perf/thresholds.md`） |
| Android Lint（CI 的跑法；錯誤會讓建置失敗，加入時就有的警告記在 `android/app/lint-baseline.xml`，新的警告會列出來） | `cd android && ./gradlew :app:lintSideloadDebug :app:lintPlayDebug` |
| Android 單元測試（本機沒有 SDK 時：裝 `cmdline-tools` 與 `platforms;android-36.1`、`build-tools;36.0.0`，`local.properties` 寫 `sdk.dir`；`gradlew` 由 `flutter build` 產生，或在空資料夾 `gradle wrapper --gradle-version 9.9.4` 後複製過來） | `cd android && ./gradlew :app:testSideloadDebugUnitTest :app:testPlayDebugUnitTest` |
| 本機建置 APK（沒有 `android/key.properties` 時 release 會失敗；只想試裝時加 `-PallowDebugSignedRelease=true`，產出以 debug 金鑰簽署，不能覆蓋正式版） | `flutter build apk --release --flavor sideload -PallowDebugSignedRelease=true --target-platform android-arm64 --split-debug-info=build/symbols` |
| 本機建置 Play 版（App Bundle；還沒上架，只用來檢查它沒有自我更新） | `flutter build appbundle --release --flavor play -PallowDebugSignedRelease=true` |

全部模組一次檢查：在根目錄 `pwsh ./tooling/run-host-checks.ps1 -Package all`（每個模組依序 pub get、格式、analyze、測試）；只檢查一個用 `-Package modules/loans` 這樣的路徑。

在根目錄的其他檢查：`python3 tooling/docs/check_docs.py`（文件的連結與摘要行）、`python3 tooling/mutation/test_mutate.py`（變異測試的錨點）。

## 套件升級

每個發行版前做一次，記在下表；Dependabot 的更新 PR 合併時也記一列。沒做的版本也寫一列，說明為什麼沒做：

1. 每個有 `pubspec.lock` 的模組跑 `pub upgrade`（只在 `pubspec.yaml` 允許的範圍內動，lockfile 會變）。
2. 每個模組的 analyze 與測試、App 的全部檢查與截圖比對都通過才留下。
3. `pub outdated` 裡仍升不上去的，寫下原因；主版本的升級（例如 `flutter_lints` 7）各自一個 PR，看過變更紀錄再做。
4. 升不上去的套件數只准變少；變多要寫原因。
5. 刻意固定的套件在 `.github/dependabot.yml` 加 `ignore`（寫原因與重新評估日期），不讓每週的更新 PR 一直開著。目前只有 `sqlite3`：固定 3.8.0，忽略更高版本；3.9.x 的修正（worker 傳 64 位元整數、SQL 含 NUL 字元）要在換版時與 SQLCipher 的建置一起評估，最晚 2027-03-31 重新評估。`dependabot_test.dart` 檢查忽略範圍從各模組固定的版本開始。

| 日期 | 版本 | 升了什麼 | 升不上去的與原因 |
| --- | --- | --- | --- |
| 2026-11-19 | 0.18.0 | 架構檢查直接用的 analyzer 14.4 → 14.7（各模組必須同一版，`lockfile_consistency_test`）；全部模組的間接套件小版本：coverage 1.16、crypto 3.0.8、native_toolchain_c 0.19.6、vm_service 15.4、shelf 1.4.3 等；直接依賴都已是最新 | 3 個：`sqlite3` 固定 3.8.0（SQLCipher 的建置設定綁這一版，`infrastructure/storage`、`vault` 一起換）；`material_color_utilities`、`test_api` 由 Flutter SDK 鎖定，跟著升 Flutter |
| 2026-11-20～11-21 | 0.18.1～0.22.0 | 沒有升級：這七版距 0.18.0 的升級只有一、兩天，各模組的 `pubspec.lock` 在這段期間沒有任何外部套件的版本變動（git 歷史） | 同 0.18.0 |
| 2026-12-16 | 0.23.0 之前 | Dependabot #208：`test` 1.33.0 → 1.34.0（連帶 `test_api` 0.7.16、`test_core` 0.6.22，不再需要 `node_preamble`），十二個純 Dart 套件一起換（`lockfile_consistency_test`）；`unorm_dart` 0.3.3 → 0.3.4（`infrastructure/vault`，經它進到 App 的 lockfile）。這次只合併 Dependabot 的 PR，沒有跑整套 `pub upgrade` 與 `pub outdated` | `sqlite3` 仍固定 3.8.0（第 5 點）；其餘在下一列清點 |
| 2026-12-26 | 0.23.0 | 一次換掉 Dependabot #212、#214、#222 的更新，每個 lockfile 都一致：Gradle 9.9.3 → 9.9.4，`uuid` 4.7.0，`analyzer` 14.8.0，`flutter-action` 2.24.0、`setup-dart` 1.9.0、`osv-scanner-action` 2.8.1。再跑整套 `pub upgrade`：`native_toolchain_c` 0.19.7，以及只有測試用到的 `coverage`、`cli_util`、`http_parser`、`shelf_static`、`shelf_packages_handler` 小版本 | 3 個，和 0.18.0 一樣：`sqlite3` 固定 3.8.0（第 5 點）；`material_color_utilities`、`test_api` 由 Flutter SDK 鎖定 |
| 2026-12-27 | 0.24.0 | 沒有升級：距 0.23.0 的升級一天，App 跑 `pub upgrade --dry-run` 沒有可換的 | 同 0.23.0 |

## 工具

| 工具 | 做什麼 |
| --- | --- |
| `tool/move.py` | 搬 Dart 檔並改好所有 import 與 part（用 git mv） |
| `tool/reroute.py` | 成員搬家或改名後，依分析器的錯誤逐一改寫呼叫處（不靠文字比對） |
| `tool/glyphs.py` | 定義所有圖示，產生 `packages/design/lib/glyphs.dart`（不要手改產生的檔） |
| `tool/test_ledger.py` | 產生五年份（2021-11～2026-11）、約 8,000 筆的測試帳本 `test-ledger.etbk`（密碼 `test1234`）：多家銀行、三張信用卡、外幣、車貸、代墊、十檔股票與每年配息、每年旅行、分期與退款、預算與定期。產生時自己檢查：除了信用卡與車貸，任何帳戶任何一天都不會變負；賣出不超過持股、配息時有持股；日期不超過今天；到期的卡費都繳了。不對就停下並說出哪一天、哪個帳戶，CI 打包時就會擋下 |
| `tool/subset_fonts.py` | 把 Noto Sans TC 縮成 App 用得到的字（需要 `fontTools`；改了常用字清單或畫面用到新字時重跑） |
| `tool/google_notices.py`、`tool/notice_files.py` | 依 Android 的 Gradle lockfile 收集 Google 程式庫與 Apache NOTICE 的授權聲明，寫進 `assets/licenses/`（「開源授權」頁讀它）；`Gradle locks` 工作流程也會產生 |
| `tool/check_bench.dart` | 比較模擬器量到的時間與 `test/perf/thresholds.json` 的門檻 |
| `tool/known_defects_still_fail.dart` | 確認 `test/known_defects` 裡還略過的測試打開後仍會失敗 |
| `tool/screenshots/` | 依 `test/support/places.dart` 拍每頁淺色、深色截圖 |
| `tool/app_icon.svg` | App 圖示原稿 |

## CI

工作流程都在 `.github/workflows/`；「PR」指以 main 為目標的 PR，路徑條件寫在各檔的 `on:`。

| 工作流程（檔案） | 什麼時候 | 做什麼 |
| --- | --- | --- |
| `V2 integration validation`（`integration-validation.yml`） | PR 與 push 到 main，改到 `apps/`、`modules/`、`packages/`、`infrastructure/`、`tooling/`、`.github/` 時；可手動 | `dart`：版號不得下降、純 Dart 套件的格式、analyze、測試（含 `tooling/rules` 的 `repo_test.dart`：規則檢查器對整個 repo）、覆蓋率下限、變異測試錨點；`flutter-modules`：`shell`、`design`、每個模組的檢查與覆蓋率下限；`flutter-app`（與 `flutter-modules` 同時跑）：已知缺陷（有略過的才開旗標重跑）、其他時區、App 的檢查與計時關卡、記憶體關卡、狀態摘要與宣告覆蓋率與 App 的覆蓋率下限（`after_app_tests.dart`，一個行程）、截圖；`flutter-host`：兩者都通過才通過（分支規則要的必過檢查）；`baseline-protection`（只在 PR）：既有的基線檔不能刪改，除非 commit 寫明理由 |
| `Android APK`（`android.yml`） | PR 改到 `apps/`、`modules/`、`packages/`、`infrastructure/` 或建置設定時；main 上 `V2 integration validation` 通過後；可手動 | `build`：檢查 Gradle lockfile、版本號大於最新 release、建 APK、Kotlin 單元測試、Android Lint（兩個版本；有錯誤就失敗）、在模擬器上打開、16 KB 頁對齊，另建測試版（artifact `test-app`）並在模擬器打開；`play`：建 Play 版 App Bundle，確認它不能自我更新；只在 main：`sign`（Environment `release-signing`，換正式簽章並附建置來源證明）→ `publish`（每個版號一個 release `v<版號>`，保留最近 5 個 release） |
| `V2 web preview`（`web-preview.yml`） | PR 與 push 到 main，改到 `apps/`、`modules/`、`packages/`、`infrastructure/` 時；可手動 | `build` 以唯讀權限建網頁預覽並存成 artifact；main 的由不建置、只有寫入權的 `store` 推到 `refs/previews/web` |
| `Emulator timings`（`emulator.yml`） | PR 改到 Android 端、整合測試、效能門檻、帳本的儲存或 `infrastructure/storage` 時；push 到 main 改到帳本、Android 端、`packages/`、`infrastructure/` 時；可手動 | 在模擬器上量載入、捲動、存檔時間並比門檻，跑 Android 端的裝置測試（Keystore、通知、相片等） |
| `Gradle locks`（`gradle-locks.yml`） | 任何 PR 改到 `apps/expense_tracker/android/`、App 的 `pubspec.lock` 或任一工作流程時；可手動 | 重新產生 Android 的 Gradle lockfile 與授權聲明（artifact `gradle-lockfiles`、`license-notices`），和已提交的不同就失敗 |
| `Supply chain`（`supply-chain.yml`） | PR 改到任一 `pubspec.lock`、Gradle lockfile、`.github/` 的工作流程或 action、`tooling/licenses/`、`tooling/ci/` 時；每週一 03:17 UTC；可手動 | `osv`：OSV 掃描所有鎖住的相依的已知弱點（它的授權欄對 pub 套件多是 UNKNOWN，只供參考）；`licenses`：讀每個 Dart 套件自己的授權檔，不在 [允許清單](../tooling/licenses/README.md) 上就失敗；`pins`：每個以 SHA 釘住的 action 都要是它自己版本庫某個 release tag 的 commit，而且是旁邊註明的那一版（`tooling/ci/verify_action_pins.py`，要連網，所以不在一般 PR 檢查裡） |
| `Mutation score (nightly)`（`mutation.yml`） | 每天 02:43 UTC；可手動 | `runner`：變異測試工具與錨點的自我測試；`area`：每一區把計算改壞一處，看測試抓不抓得到，分數不得低於 `tooling/mutation/baseline.json`；`alarm`（只在排程執行）：失敗時開或更新 issue「Nightly mutation score failed」，之後第一個通過的晚上留言並關閉 |
| `Docs`（`docs.yml`） | 每個 PR；push 到 main 改到 Markdown 或 `tooling/docs/` 時；可手動 | `links`：`check_docs.py` 的自我測試，再不連網檢查每個相對連結與錨點、`docs/` 每份的摘要行、ADR 都在 `docs/README.md` 的表上 |
| `Flutter tools`（`flutter-tools.yml`） | push 到 `tools/*` 分支（`-done` 除外） | 代為更新 lockfile 與排版，推到 `tools/<名稱>-done` |

依改到哪裡，PR 跑的工作流程：

- 只改文件（`docs/` 或根目錄的 Markdown）：只跑 `Docs`。
- 改到 `apps/`、`modules/`、`packages/` 或 `infrastructure/`（套件裡的 README 也算）：`V2 integration validation`、`Android APK` 與 `V2 web preview`，另加 `Docs`；改到 Android 端或帳本的儲存時也跑 `Emulator timings`。
- 只改 `tooling/`：只跑 `V2 integration validation`（與 `Docs`）。

`V2 integration validation` 的 job 由 `tooling/architecture_checks/test/validation_jobs_test.dart` 檢查：

- `flutter-host` 要等 `flutter-modules` 與 `flutter-app`，兩者都成功才算過（`if: always()`，否則一個失敗時它被略過，分支規則會當成通過）。
- 每個套件只在一個 job 裡測，覆蓋率下限在寫出 `lcov.info` 的同一個 job 裡讀。

Gradle 從 Maven Central 或 Google 下載失敗（HTTP 429、5xx、逾時）時，CI 的 Gradle job 先跑 `.github/actions/gradle-retries`：每個檔最多試 6 次，間隔 2、4、8、16、32 秒（Gradle 預設 3 次、1 與 2 秒）。設定只寫在跑者的 `~/.gradle/gradle.properties`，不改專案設定，也不改 Gradle 快取的 key。

這些觸發條件由 `tooling/architecture_checks/test/workflow_paths_test.dart` 檢查：它從磁碟上找出每個有 `pubspec.yaml` 或 Gradle 建置檔的頂層資料夾，確認都在驗證的 `paths` 裡，App 經由路徑相依用到的頂層資料夾也都在 Android 建置與網頁預覽的 `paths` 裡，新增的頂層資料夾不會被漏掉。分支保護與必過檢查的設定見 [android.md](android.md#分支保護)。

## 發版

要發布時，同一個 PR 做完下面幾項再合併：

1. 改 `apps/expense_tracker/pubspec.yaml` 的版號（規則見 [ADR-0011](adr/0011-version-numbers.md)）；沒改版號的 PR 合併後不發布，等下一個升版的 PR 一起發。
2. **`whats_new.txt` 與 `pubspec.yaml` 的版號一起改**：`apps/expense_tracker/whats_new.txt` 寫這一版給使用者看的三行以內，會出現在 App 的更新浮窗；沒改就會顯示上一版的內容。
3. **[CHANGELOG.md](CHANGELOG.md) 的「未發布」段不為空**：把它改成這一版的標題（版號與一句話），上面留一個空的「未發布」。手機上值得留意的新行為寫進 [acceptance.md](acceptance.md)。
4. **README 的截圖不過時**：這一版改到 README 截圖裡的頁面（頁名、文字、版面）時，重產 `docs/images` 的六張圖：在 `apps/expense_tracker` 跑 `SHOTS_ONLY=<頁名,…> flutter test tool/screenshots`，再照 `tool/screenshots/frame_readme.py` 開頭寫的頁面與顏色把它們框起來。
5. PR 合併到 main：驗證通過後自動建置、簽章（`sign` 在 GitHub Environment `release-signing` 執行；四個 `ANDROID_PREVIEW_*` secret 目前仍在儲存庫層級，不可刪除，見 [D1](decisions.md#d1)），版號是新的才發布；GitHub 上保留最近 5 個 release（含 APK）可退回，更早的 release 刪掉、標籤保留；手機在 App 內就能更新。

手機接上電腦時（USB 偵錯，Claude 桌面版的遠端控制分享專案資料夾），可以在真機上跑模擬器的同一套 Android 測試：`cd apps/expense_tracker/android && ./gradlew :app:connectedSideloadDebugAndroidTest`。

**測試版**：同一個 App，第一次打開就有一本假帳（以打開那天為今天，加密方式和正式版一樣，沒有密碼），拿來看畫面、試操作，不動正式版的帳本（[D219](decisions.md#d219)）。在 `apps/expense_tracker` 跑 `flutter build apk --profile --flavor sideload -t lib/main_dev.dart --target-platform android-arm64`，或拿 `Android APK` 每次建置留下 3 天的 artifact `test-app`。簽章每次不同，要換新的一份，先移除手機上的「Extra（測試）」再裝；想重新產生假帳，清除它的資料再打開。

**手機上有正式版的帳本時**：debug 與 profile 建置的套件名結尾是 `.dev`（名稱「Extra（測試）」），和正式版並存，跑完被移除的是它（[D218](decisions.md#d218)）。release 建置的套件名和正式版相同，不要對那支手機跑 `flutter run --release` 或 `flutter install`：簽章不同裝不上時，Flutter 會先移除舊的 App，帳本跟著不見。正式版只用 `adb install -r <簽章過的 APK>` 更新。

版本號（versionCode）是 `BUILD_BASE`（`android.yml`，目前 10000）加工作流程的執行次數；工作流程改名或重建會讓執行次數歸零，所以 main 的建置會先確認新版本號大於最新 release 的，否則失敗（見 [android.md](android.md#下載安裝檔)）；`APP_VERSION`、`APP_BUILD`、`APP_COMMIT` 會顯示在「設定 › 關於」。

## 除錯

- 除錯符號不在 APK 裡，每次建置存成 artifact `symbols-<commit>`（90 天），用 `flutter symbolize` 還原堆疊。
- 「設定 › 關於」長按版本那張卡，打開「效能與診斷」（開發版直接列在頁面上）：可看載入與影格時間、最近的背景錯誤，並匯出診斷紀錄。
