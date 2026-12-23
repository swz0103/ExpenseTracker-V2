# ledger_captures

> 自動帶入模組（Flutter 套件）：把手機的刷卡通知、銀行的信與帳單、財政部的載具信讀成一筆一筆等確認的消費，放在「通知匣」，勾好一次入帳。依賴 `core`、`domain`（發票檔的讀法）、`design`、`kernel`、`shell`、`ledger_entries`，不依賴其他模組。

## 做什麼

- `calc/`：`NoticeReader` 是讀得懂的銀行，一家一個；`captureFrom` 把一則通知讀成 `Capture`，看不懂的（外幣、退款）不猜，原文留著給人看。`MailReader` 是讀得懂的信，一種一個；財政部的讀附檔，發票的備註由 App 給的 `InvoiceNote` 寫。帳單在 `calc/pdf/`（打開有密碼的 PDF，只認國泰用的那一種鎖）、`billOn`（把字放回各欄）與 `newOn`（帳本還沒有的才留）。`draftsOf` 算出每一筆入帳後的樣子：末四碼對到哪張卡、店名與分類照你上次怎麼記、帳本裡是不是像已經記過了。發票沒寫誰付的，記在你選的帳戶（`CapturesBook.lastPayer`）。`groupsOf` 一張卡一組，發票自己一組。`sureOf` 挑出什麼都不用問的，給「刷卡自動入帳」用。
- `model/`：`CapturesBook` 是讀寫帳本的窄介面、`CaptureSources` 是從哪裡聽到消費（通知、信件）與開著自動入帳沒有，都由 App 實作；`CaptureWords` 是模組的全部用詞，`NoticeWords` 是銀行通知的寫法。
- `feature/`：頁面 `CapturesPage`（通知匣）、`CapturesDonePage`（處理過的），「設定 › 匯入與匯出」的 `AccessCard`（讀刷卡通知）、`MailCard`（從 Gmail 帶入，帳單密碼在 `BillSheet`）與 `SelfBookingCard`（刷卡自動入帳）；`CapturesModule.install` 把它們加到 `ShellPoints`。

## 加一家銀行

1. 要有那家 App 的通知原文，記在 [auto-import-samples.md](../../docs/ui-redesign/auto-import-samples.md)；沒有樣本的不加。
2. `NoticeReader` 加一項：App 的套件名、只有刷卡通知才有的標記、怎麼讀。
3. Android 的 `CardNotices.APPS` 加同一個套件名與標記（`NativeWords`）；`notice_adapter_test` 對照兩邊一致。
4. 設定裡的說明 `CaptureWords.accessReads` 寫到的銀行、[隱私權政策](../../docs/privacy.md) 一起改。

## 對外入口

程式都在 `lib/src/`（`calc/`、`model/`、`feature/`）；模組外只 import 下面的入口檔（[ADR-0016](../../docs/adr/0016-module-entry-files.md)），由 `package_dependencies_test` 守住。

| 入口 | 給誰 | 匯出（`lib/src/` 下） |
| --- | --- | --- |
| `lib/ledger_captures.dart` | App 的 `lib` | `calc/` 的讀法、`model/` 的介面與用詞 |
| `lib/feature.dart` | App 的組裝點 `app/modules.dart` | `feature/captures_module.dart`、`feature/captures_looks.dart` |

## 不做什麼

- 不碰手機：收通知在 Android 的 `CardNotices.kt`，問權限在 App 的 `features/captures/`。
- 不自己入帳：按了「入帳」才寫進帳本；「刷卡自動入帳」由 App 的 `CaptureIntake` 做，這裡只說哪幾筆夠確定。
- 不解壓縮、不存密碼：PDF 用的解壓縮（`Inflate`）和帳單密碼由 App 給（`MailDesk`）。
- 不判斷兩則通知是不是同一筆：那是 `ledger_entries` 的 `Capture.sameAs`。
