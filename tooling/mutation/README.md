# tooling/mutation：變異測試

> 把帳本的計算一次改壞一個小地方（`>=` 改成 `>`、少一天、拿掉「以今日為準」的過濾…），看測試有沒有抓到。沒抓到的（SURVIVED）就是測試的缺口。

- 每晚由 `.github/workflows/mutation.yml` 跑一次。
- 夜間執行失敗時，`alarm` 工作（`.github/scripts/scheduled-alarm.sh`，只用 `GITHUB_TOKEN`）會開一個 issue「Nightly mutation score failed」，列出失敗的區與執行連結；已經開著就留言。
- 之後第一個通過的晚上，留言並關閉它。

## 檔案

| 檔案 | 用途 |
| --- | --- |
| `mutate.py` | 執行器：套用一個變異、跑那一區的測試、還原檔案 |
| `mutants.py` | 變異清單 `(id, 區, 檔案, 原文, 改成)`；`AREAS` 是每一區跑哪些測試，可以是一串，任一個失敗就算抓到；`EQUIVALENT` 是改了也不會改變行為的，`NO_MUTANTS` 是沒有變異的套件，兩者都要寫理由 |
| `baseline.json` | 每一區的最低分數（整數百分比），**只准升高** |
| `test_mutate.py` | 執行器的測試，也核對清單：每一條原文、每個套件、每一區（不需要 Dart） |

## 結果怎麼算

| 結果 | 意思 |
| --- | --- |
| `KILLED` | 有測試失敗（或逾時） |
| `SURVIVED` | 測試全過，沒有測試注意到這個改動 |
| `EQUIVALENT` | 列在 `mutants.EQUIVALENT`，不計分 |
| `INVALID` | 原文找不到或不只一處，或改了編譯不過。不計分，但 `--check` 會失敗：把那一行改指向新的程式。`test_mutate.py` 也核對每一條原文恰好出現一次，所以 PR 就會擋下 |

分數 = KILLED ÷（KILLED + SURVIVED），無條件捨去成整數百分比。

## 涵蓋到哪裡

| 範圍 | 有變異的 |
| --- | --- |
| 帳本的計算 | `packages/core`、`packages/domain`、`packages/ledger/` 的三個套件，App 的餘額、報表、帳單、固定收支與提醒 |
| 各功能的計算 | `modules/` 的每一個：預算、卡片、目標、借還款、對獎、匯率、回顧、報表、固定收支、投資、通知與信件的解讀、匯入的比對 |
| 存放與備份 | `infrastructure/vault` 的備份、金鑰與密碼規則，`infrastructure/storage` 的加密檔與分頁讀取 |
| 行情 | `infrastructure/market` 讀各來源的部分 |

沒有變異、只靠一般測試的：

- Android 的 Kotlin（小工具、通知、鬧鐘、安裝更新）。
- App 的畫面與串接：`features/` 的頁面、Google 雲端硬碟與信箱的連線、更新的下載、記錄寫進帳本與讀回。
- `tooling/` 與工作流程本身。
- `NO_MUTANTS` 列的套件。

100 分的意思是清單上的每個改動都有測試抓到，不是每一行都試過：每一區只挑算錯最傷、或最容易寫錯的地方。

## 怎麼跑

執行器會**直接改檔案**（每個變異跑完就還原），所以一律在 `git archive` 的複本上跑，不要在 checkout 裡跑；根目錄有 `.git` 時會拒絕（除非加 `--in-place`）。

```
copy=$(mktemp -d)
git archive HEAD | tar -x -C "$copy"
python3 "$copy/tooling/mutation/mutate.py" --areas report,budget --out /tmp/report.tsv
```

- `--areas core,trade,...` 或 `all`；區名見 `mutants.AREAS`。
- `--out FILE`：結果一行一個變異，邊跑邊寫；**已經在檔案裡的變異不會重跑**，中斷後用同一個 `--out` 再跑就會接著跑。
- `--ids report-14,report-23` 或一個列了 id 的檔案：只跑這些。
- `--wide`：每個變異改跑 `AREAS_WIDE` 那一大組 app 測試，用來確認「這一區的測試沒抓到，但別處有抓到」。
- `--check`：任何一區低於 `baseline.json`、`baseline.json` 裡的一區完全沒有分數，或有過時的變異，就失敗（退出碼 1）；高於時提示更新。
- `--update`：把 `baseline.json` 提高到這次的分數，**不會調低**。

開始變異前，每一區的測試會先原樣跑一次；原本就失敗時直接停止（不然每個變異都會算成 KILLED）。

執行器的測試：`python3 tooling/mutation/test_mutate.py`。

## 新增或修改變異

每個套件（`apps`、`packages`、`modules`、`infrastructure` 底下有 `pubspec.yaml` 的）都要有變異，或在 `NO_MUTANTS` 寫明為什麼沒有，`test_mutate.py` 會核對。新的區要同時加進 `AREAS`、`baseline.json` 與 `.github/workflows/mutation.yml` 的清單。

在 `mutants.py` 對應的區段加一行 `M('區', 檔案, '原文', '改成')`。id 依區內順序編號，所以**只往後加**，不要在中間插入（會讓之前的結果對不上）；程式改了、原文不見了，就在原位置把原文改成新的對應寫法，保留 id。

一個變異存活時，先判斷：

1. 真的缺測試 → 補一個行為測試（字面期望值，算式寫在註解）。
2. 改了也不會改變行為 → 加進 `EQUIVALENT`，寫清楚為什麼，理由以它所在的函式或成員名稱開頭（`forecast: …`、`CardSchedule._closesAround: …`、`statementDue's cache key: …`）。`test_mutate.py` 會核對這個名稱真的包住那段原文，免得編號移位時理由套到別的變異上。
3. 在別處的測試抓得到（`--wide` 才 KILLED）→ 最好還是在那一區補一個測試。
4. 其實是程式算錯 → 修程式並補測試。

補完測試後，在複本上用 `--ids` 重跑那些變異，再用 `--update` 提高基線。
