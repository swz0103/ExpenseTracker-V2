# ledger_cards

> 信用卡模組（Flutter 套件）：信用卡頁顯示什麼（上一期帳單與還欠多少、結帳後已刷、可用額度、分期中的消費、今年的回饋與年費）與那一頁。依賴 `core`、`design`、`domain`、`kernel`、`shell`、`ledger_entries`、`ledger_accounts`，不依賴其他模組。

## 做什麼

- `calc/card_summary.dart`：`CardSummary` 從帳本算出信用卡頁的每個數字。
- `model/`：`CardBook` 是讀帳本的窄介面（帳單、繳款日、未出帳、分期、餘額），由 App 實作；`CardWords` 是用詞。
- `feature/`：`CardPage`，登記為信用卡帳戶的專屬頁（`accountPages`）。

## 規則

- 回饋與年費以固定的種類辨識，不看標籤文字；已用額度在結帳日當天也只算一次。
- 卡片怎麼出帳只問 `ledger_accounts` 的 `BillingPolicy`，和帳單、帳戶頁同一個答案。

## 不做什麼

- 繳卡費與分期入帳在 App 的記一筆。
