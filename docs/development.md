# 開發

> 怎麼在本機跑起來、跑哪些檢查、CI 做什麼、怎麼發版。寫程式的規則在 [conventions.md](conventions.md)。

## 環境

- Flutter 3.47.5（Dart 跟著它）；Android 建置要 Android SDK 與 JDK 17。
- 每個模組各有 `pubspec.lock`，一律 `pub get --enforce-lockfile`。
- 沒有 Flutter 時：把分支推到 `tools/<名稱>`，`Flutter tools` 工作流程會更新 lockfile 並排版到 `tools/<名稱>-done`。

## 常用指令

在 `apps/expense_tracker` 下：

| 做什麼 | 指令 |
| --- | --- |
| 全部測試 | `flutter test`（計時關卡也一起跑；電腦忙時它們會標成略過並印出「INCONCLUSIVE」，不會算通過） |
| 計時以外的測試（CI 的跑法） | `flutter test --exclude-tags timing` |
| 只跑計時關卡（CI 的跑法：一次一個檔案、不收集覆蓋率；超過門檻只重新量測一次（不重跑整個測試，正確性檢查失敗就直接失敗），連續兩次超標才失敗，量測輸出存在 `build/timing.txt`，CI 留成 `timing` artifact） | `flutter test --tags timing --concurrency=1` |
| 只看規則 | `flutter test test/rules`，以及 `tooling/architecture_checks` 裡的 `dart test` |
| 只看版面 | `flutter test test/rules/layout_common_test.dart` |
| 分析與排版 | `flutter analyze`、`dart format lib test` |
| 網頁預覽 | `flutter run -d chrome -t lib/main_preview.dart` |
| 截圖 | `flutter test tool/screenshots`（`SHOTS_ONLY=頁名,頁名` 只拍幾頁，`SHOTS_TEXT=200` 用 Android 最大字級），存到 `build/screenshots` |
| 效能基準（需要時才跑） | `BENCH=1 flutter test test/perf/`：10 萬筆的寫入與開帳本、帳本運算、總覽一幀 |
| Android 單元測試（本機沒有 SDK 時：裝 `cmdline-tools` 與 `platforms;android-36`、`build-tools;36.0.0`，`local.properties` 寫 `sdk.dir`；`gradlew` 由 `flutter build` 產生，或在空資料夾 `gradle wrapper --gradle-version 9.3.1` 後複製過來） | `cd android && ./gradlew :app:testSideloadDebugUnitTest :app:testPlayDebugUnitTest` |
| 本機建置 APK（沒有 `android/key.properties` 時 release 會失敗；只想試裝時加 `-PallowDebugSignedRelease=true`，產出以 debug 金鑰簽署，不能覆蓋正式版） | `flutter build apk --release --flavor sideload -PallowDebugSignedRelease=true --target-platform android-arm64 --split-debug-info=build/symbols` |
| 本機建置 Play 版（App Bundle；還沒上架，只用來檢查它沒有自我更新） | `flutter build appbundle --release --flavor play -PallowDebugSignedRelease=true` |

全部模組一次檢查：在根目錄 `./tooling/run-host-checks.ps1 -Package all`（每個模組依序 pub get、格式、analyze、測試）。

## 套件升級

每個發行版前做一次，記在下表：

1. 每個有 `pubspec.lock` 的模組跑 `pub upgrade`（只在 `pubspec.yaml` 允許的範圍內動，lockfile 會變）。
2. 每個模組的 analyze 與測試、App 的全部檢查與截圖比對都通過才留下。
3. `pub outdated` 裡仍升不上去的，寫下原因；主版本的升級（例如 `flutter_lints` 7）各自一個 PR，看過變更紀錄再做。
4. 升不上去的套件數只准變少；變多要寫原因。
5. 刻意固定的套件在 `.github/dependabot.yml` 加 `ignore`（寫原因與重新評估日期），不讓每週的更新 PR 一直開著。目前只有 `sqlite3`：固定 3.8.0，忽略更高版本；3.9.x 的修正（worker 傳 64 位元整數、SQL 含 NUL 字元）要在換版時與 SQLCipher 的建置一起評估，最晚 2027-03-31 重新評估。`dependabot_test.dart` 檢查忽略範圍從各模組固定的版本開始。

| 日期 | 版本 | 升了什麼 | 升不上去的與原因 |
| --- | --- | --- | --- |
| 2026-11-19 | 0.18.0 | 架構檢查直接用的 analyzer 14.4 → 14.7（各模組必須同一版，`lockfile_consistency_test`）；全部模組的間接套件小版本：coverage 1.16、crypto 3.0.8、native_toolchain_c 0.19.6、vm_service 15.4、shelf 1.4.3 等；直接依賴都已是最新 | 3 個：`sqlite3` 固定 3.8.0（SQLCipher 的建置設定綁這一版，`infrastructure/storage`、`vault` 一起換）；`material_color_utilities`、`test_api` 由 Flutter SDK 鎖定，跟著升 Flutter |

## 工具

| 工具 | 做什麼 |
| --- | --- |
| `tool/move.py` | 搬 Dart 檔並改好所有 import 與 part（用 git mv） |
| `tool/reroute.py` | 成員搬家或改名後，依分析器的錯誤逐一改寫呼叫處（不靠文字比對） |
| `tool/glyphs.py` | 定義所有圖示，產生 `packages/design/lib/glyphs.dart`（不要手改產生的檔） |
| `tool/test_ledger.py` | 產生五年份（2021-11～2026-11）、約 8,000 筆的測試帳本 `test-ledger.etbk`（密碼 `test1234`）：多家銀行、三張信用卡、外幣、車貸、代墊、十檔股票與每年配息、每年旅行、分期與退款、預算與定期。產生時自己檢查：除了信用卡與車貸，任何帳戶任何一天都不會變負；賣出不超過持股、配息時有持股；日期不超過今天；到期的卡費都繳了。不對就停下並說出哪一天、哪個帳戶，CI 打包時就會擋下 |
| `tool/screenshots/` | 依 `test/support/places.dart` 拍每頁淺色、深色截圖 |
| `tool/app_icon.svg` | App 圖示原稿 |

## CI

| 工作流程 | 什麼時候 | 做什麼 |
| --- | --- | --- |
| `V2 integration validation` | PR 與 main | `dart`：純 Dart 模組；`flutter-host`：App 的 analyze、測試、截圖（artifact `screenshots`） |
| `Android APK` | PR 與驗證過的 main | `build`（看不到金鑰）→ `sign`（apksigner 換正式簽章）→ `publish`（每個版號一個 release `v<版號>`） |
| `V2 web preview` | PR 與 main | 建網頁預覽 |
| `Emulator timings` | main | 模擬器量測載入、捲動、存檔時間 |
| `Supply chain` | 每週 | OSV 弱點與授權掃描 |
| `Docs` | 每個 PR、改到 Markdown 的 main | `links`：`tooling/docs/check_docs.py` 不連網檢查每個相對連結與 `#` 標題錨點、`docs/` 每份的摘要行、ADR 都在 `docs/README.md` 的表上 |
| `Flutter tools` | `tools/*` 分支 | 代為更新 lockfile 與排版 |

只改文件的 PR 只跑 `Docs`；分支保護與必過檢查的設定見 [android.md](android.md#分支保護)。

## 發版

1. 要發布時才改 `apps/expense_tracker/pubspec.yaml` 的版號（規則見 [ADR-0011](adr/0011-version-numbers.md)）；沒改版號的 PR 合併後不發布，等下一個升版的 PR 一起發。
2. 改 `apps/expense_tracker/whats_new.txt`：三行以內、給使用者看，會出現在 App 的更新浮窗。
3. 在 [CHANGELOG.md](CHANGELOG.md) 加一節；手機上值得留意的新行為寫進 [acceptance.md](acceptance.md)。
4. PR 合併到 main：驗證通過後自動建置、簽章（簽章金鑰在 GitHub Environment `release-signing`，需審核）；版號是新的才發布；GitHub 上保留最近 5 個 release（含 APK）可退回，更早的 release 刪掉、標籤保留；手機在 App 內就能更新。

手機接上電腦時（USB 偵錯，Claude 桌面版的遠端控制分享專案資料夾），可以在真機上跑模擬器的同一套 Android 測試：`cd apps/expense_tracker/android && ./gradlew :app:connectedSideloadDebugAndroidTest`。

版本號（versionCode）是 `BUILD_BASE`（`android.yml`，目前 10000）加工作流程的執行次數；工作流程改名或重建會讓執行次數歸零，所以 main 的建置會先確認新版本號大於最新 release 的，否則失敗（見 [android.md](android.md#下載安裝檔)）；`APP_VERSION`、`APP_BUILD`、`APP_COMMIT` 會顯示在「設定 › 關於」。

## 除錯

- 除錯符號不在 APK 裡，每次建置存成 artifact `symbols-<commit>`（90 天），用 `flutter symbolize` 還原堆疊。
- 「設定 › 關於 › 效能與診斷」可看載入與影格時間、最近的背景錯誤，並匯出診斷紀錄。
