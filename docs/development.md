# 開發

> 怎麼在本機跑起來、跑哪些檢查、有哪些工具、CI 做什麼。寫程式的規則在 [conventions.md](conventions.md)，發版在 [release.md](release.md)。

## 環境

| 需要什麼 | 版本 | 用在哪裡 |
| --- | --- | --- |
| Flutter（Dart 跟著它） | Flutter 3.47.5 | App、`packages/`、`modules/`、`infrastructure/`、`tooling/` |
| Android SDK 與 JDK 17 | compileSdk 36.1 | Android 建置與 Kotlin 單元測試 |
| Python 3 | 只用標準程式庫 | 文件檢查、變異測試、授權聲明；`subset_fonts.py` 另需 `fontTools` |
| PowerShell 7（`pwsh`） | 選用 | 一次檢查全部模組的 `tooling/run-host-checks.ps1` |

- 記憶體 8 GB 以上，磁碟留 15 GB。記憶體較少時，在 `~/.gradle/gradle.properties` 寫 `org.gradle.jvmargs=-Xmx2G -XX:MaxMetaspaceSize=1G`。
- 每個模組各有 `pubspec.lock`，一律 `pub get --enforce-lockfile`；Android 的相依由 Gradle lockfile 鎖住。

## 快速上手

1. 裝好上表的工具。
2. 在 `apps/expense_tracker` 跑 `flutter pub get --enforce-lockfile`。
3. 跑測試：`flutter test --exclude-tags timing`。
4. 想直接看畫面：`flutter run -d chrome -t lib/main_preview.dart`，資料是範例帳本。
5. 改到 Android：`flutter build apk --debug --flavor sideload` 會產生 `gradlew`，之後在 `android` 跑 `./gradlew :app:testSideloadDebugUnitTest`。

## 常用指令

在 `apps/expense_tracker` 下：

| 做什麼 | 指令 |
| --- | --- |
| 計時以外的測試（CI 的跑法） | `flutter test --exclude-tags timing` |
| 計時關卡，一次一個檔案 | `flutter test --tags timing --concurrency=1` |
| 快速迴圈，略過隨機測試 | `flutter test --exclude-tags timing,fuzz` |
| 只看規則 | `flutter test test/rules` |
| 分析與排版 | `flutter analyze`、`dart format lib test` |
| 每頁的截圖 | `flutter test tool/screenshots`，存到 `build/screenshots`；`SHOTS_ONLY=<頁名,…>` 只拍幾頁，`SHOTS_TEXT=200` 用最大字級 |
| 效能基準，需要時才跑 | `BENCH=1 flutter test test/perf/`；數字與量法見 `test/perf/thresholds.md` |
| Kotlin 測試與 Lint | 在 `android` 跑 `./gradlew :app:testSideloadDebugUnitTest :app:lintSideloadDebug` |
| 試裝用的 release APK | `flutter build apk --release --flavor sideload -PallowDebugSignedRelease=true --target-platform android-arm64` |

在根目錄：

| 做什麼 | 指令 |
| --- | --- |
| 架構規則與基線 | `dart run tooling/rules/bin/check.dart` |
| 套件之間與工作流程的檢查 | 在 `tooling/architecture_checks` 跑 `dart test` |
| 文件的連結、路徑與寫法 | `python3 tooling/docs/check_docs.py` |
| 變異測試的原文還對得上 | `python3 tooling/mutation/test_mutate.py` |
| 全部模組一次檢查 | `pwsh ./tooling/run-host-checks.ps1 -Package all`，或 `-Package modules/loans` 只檢查一個 |

計時關卡在電腦忙時印出「INCONCLUSIVE」：本機標成略過，在 CI 上算失敗。

## 測試版

同一個 App，第一次打開就有一本假帳（以打開那天為今天，沒有密碼），拿來看畫面、試操作，不動正式版的帳本。

- 自己建置：`flutter build apk --profile --flavor sideload -t lib/main_dev.dart --target-platform android-arm64`；或下載 `Android APK` 每次建置留 3 天的 artifact `test-app`。
- 簽章每次不同：要換新的一份，先移除手機上的「Extra（測試）」再裝。想重新產生假帳，清除它的資料再打開。
- 手機上有正式版的帳本時，先看[發版與維運](release.md#手機上才看得到的)裡的注意事項。

## 工具

| 工具（在 `apps/expense_tracker/`） | 做什麼 |
| --- | --- |
| `tool/move.py` | 搬 Dart 檔並改好所有 import（用 git mv） |
| `tool/reroute.py` | 成員搬家或改名後，依分析器的錯誤逐一改寫呼叫處 |
| `tool/glyphs.py` | 定義所有圖示，產生 `packages/design/lib/glyphs.dart` |
| `tool/subset_fonts.py` | 把 Noto Sans TC 縮成 App 用得到的字；畫面用到新字時重跑 |
| `tool/test_ledger.py` | 產生五年份、約 8,000 筆的測試帳本 `test-ledger.etbk`（密碼 `test1234`），產生時自己檢查餘額與持股合理 |
| `tool/google_notices.py`、`tool/notice_files.py` | 依 Gradle lockfile 收集授權聲明，寫進 `assets/licenses/` |
| `tool/check_bench.dart` | 比較模擬器量到的時間與 `test/perf/thresholds.json` 的門檻 |
| `tool/known_defects_still_fail.dart` | 確認 `test/known_defects` 裡還略過的測試打開後仍會失敗 |
| `tool/screenshots/` | 拍每頁的淺色、深色截圖，框成 README 用的圖 |

另有 `tooling/backup_reader/read_backup.py`：不靠 App 讀出一份備份（[備份檔的格式](architecture/backup-format.md)）。

## 套件升級

每次發版前做一次，換了什麼寫在 PR 說明：

1. 每個有 `pubspec.lock` 的模組跑 `pub upgrade`。各模組直接用的同一個套件要同一版（`lockfile_consistency_test`）。
2. analyze、測試與截圖比對都通過才留下。
3. 主版本的升級各自一個 PR，看過變更紀錄再做。
4. 刻意固定的套件在 `.github/dependabot.yml` 加 `ignore`，寫原因與重新評估的日期。

目前升不上去的：`sqlite3` 固定 3.8.0，要與 SQLCipher 的建置一起評估，最晚 2027-03-31 重看；`material_color_utilities` 與 `test_api` 由 Flutter SDK 鎖定。

### 沒有機器人會升的

Flutter 與 `sqlite3` 只能自己升。`Supply chain` 每週一看一次（`tooling/ci/pinned_versions.py`）：比較新的版本出滿 30 天，就開一個 issue 列出來，之後更新同一個；決定先不升就寫原因並關掉，下一個中間碼（3.50 之後的 3.53）出滿 30 天才會再開。

- **Flutter**：同一個中間碼的修正版在下次發版前升；新的中間碼在 3 個月內升，落後兩個以上時，套件與 Android 外掛會開始不支援。
  1. 先看 [Flutter 的變更紀錄](https://github.com/flutter/flutter/blob/stable/CHANGELOG.md)，有安全性或 Android 閃退的修正就不等。
  2. 每個工作流程的 `flutter-version`、這一頁與 `build.gradle.kts` 的註解一起改（`flutter_pin_test`），再提交 `Gradle locks` 重產的鎖檔。
  3. 截圖比對、`Emulator timings` 與手機上各看一次再合併，不和功能放同一個 PR。
- **`sqlite3`**：它帶著 SQLite、SQLCipher 與 OpenSSL。這三個不在任何鎖檔裡，**弱點掃描看不到**，所以 `Supply chain` 每週另外去讀它們公布的弱點（`tooling/ci/native_advisories.py`），還沒看過的開一個 issue 列出來。收到時逐個看這個 App 碰不碰得到：
  1. 碰得到：立刻升，不等上面的日期；先看它的[變更紀錄](https://pub.dev/packages/sqlite3/changelog)哪一版換掉了。
  2. 碰不到：把編號、日期與原因寫進 `tooling/ci/native_libraries.json`，issue 下次自己關。

## 內建的表

稅率、分割、休市日、代號這些從官方抄進程式的表，註解裡有來源、`Last checked:`（上次核對的日子）與 `Next check:`（從哪一天起要再看）。到了那天，每晚的檢查會失敗並開 issue。

1. 照註解裡的來源看有沒有新的或改過的，有就改表與它的測試。
2. 沒有變也把兩個日期往後移；下次核對離這次不超過一年。
3. 新抄的表照同樣的寫法加這一行，並列進 `built_in_tables_test`；只寫了抄下來的日期而沒有這一行，測試不會過。

## CI

工作流程在 `.github/workflows/`；確切的觸發路徑寫在各檔的 `on:`。

| 工作流程 | 什麼時候 | 做什麼 |
| --- | --- | --- |
| `V2 integration validation` | 每個 PR；改到程式的 main | 版號不下降、格式、analyze、測試、覆蓋率下限、架構規則、計時與記憶體關卡、截圖；基線不能放寬 |
| `Android APK` | 改到程式的 PR；main 驗證通過後 | 建 APK 與 Play 版、Kotlin 測試、Lint、在模擬器打開；main 上簽章並發布（[發布流程](release.md#發布流程)） |
| `V2 web preview` | 每個 PR；改到程式的 main | 建網頁預覽，成品在那次執行的附件裡留 7 天 |
| `Emulator timings` | 改到 Android、帳本儲存或效能門檻 | 在模擬器量載入、捲動、存檔時間，跑 Android 的裝置測試 |
| `Android versions` | 改到 Android、版號或加密儲存的 PR；每週六 | 在能安裝的最舊與目標的最新 Android（`minSdk`、`targetSdk`）打開 App、跑裝置測試，再從上一版更新過來，確認開的是同一本帳。不是必過的檢查，發布也不等它；每週那次失敗時開一個 issue，修好後自動關 |
| `Gradle locks` | 改到 Android 建置、App 的 `pubspec.lock` 或工作流程的 PR | 重產 Gradle lockfile 與授權聲明，和已提交的不同就失敗 |
| `Supply chain` | 改到鎖檔或工作流程的 PR；每週一 | 相依的已知弱點（含建置外掛，那邊先不處理的寫在 `tooling/ci/osv-build-plugins.toml`，附原因與到期日）、套件授權在[允許清單](../tooling/licenses/README.md)上、每個 action 釘住的 SHA 對得上它的版本；每週看[沒有機器人會升的](#沒有機器人會升的)版本，與 `sqlite3` 帶的函式庫新公布的弱點 |
| `Mutation score (nightly)` | 每天 | [變異測試](../tooling/mutation/README.md)分數不得下降；內建的休市表快用完、或[內建的表](#內建的表)該再核對時提醒。失敗時開一個 issue，修好後自動關 |
| `Docs` | 每個 PR | 文件的連結、錨點、摘要、路徑與程式名稱 |

- 必過的檢查每個 PR 都會跑，只改文件的也一樣，約 15 分鐘；是哪幾項見[分支保護](release.md#分支保護)。
- `workflow_paths_test` 確認每個有套件的資料夾都在觸發路徑裡；`validation_jobs_test` 確認一個工作失敗時整體不會算通過。
- 從 Maven 下載失敗時，`.github/actions/gradle-retries` 讓每個檔最多試 6 次。

## 除錯

- 除錯符號不在 APK 裡，每次建置存成 artifact `symbols-<commit>`（90 天），用 `flutter symbolize` 還原堆疊；Android 那側的用同一個 artifact 裡的 `mapping.txt` 和 `retrace`。
- 「設定 › 關於」長按版本那張卡，打開「效能與診斷」：載入與影格時間、最近的背景錯誤，並可匯出診斷紀錄。
