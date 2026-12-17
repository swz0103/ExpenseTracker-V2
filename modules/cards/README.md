# ledger_cards

> 信用卡模組（Flutter 套件）：信用卡頁顯示什麼（上一期帳單與還欠多少、結帳後已刷、可用額度、分期中的消費、今年的回饋與年費）與那一頁。依賴 `core`、`design`、`domain`、`kernel`、`shell`、`ledger_entries`、`ledger_accounts`，不依賴其他模組。

## 做什麼

- `calc/card_summary.dart`：`CardSummary` 從帳本算出信用卡頁的每個數字；回饋、年費以固定的種類辨識，不看標籤文字（[D52](../../docs/decisions.md#d52)）；已用額度在結帳日當天也只算一次（[D67](../../docs/decisions.md#d67)）。
- `model/`：`CardBook` 是信用卡頁讀帳本的窄介面（帳單、繳款日、未出帳、分期、餘額），每個答案在 App 只有一個出處；`CardWords` 是用詞。
- `feature/`：`CardPage`；`CardsModule.install` 把頁面加到 `ShellPoints.pages`，並登記為信用卡帳戶的專屬頁（`accountPages`）。

## 對外入口

程式都在 `lib/src/`（`calc/`、`model/`、`feature/`）；模組外只 import 下面的入口檔（[ADR-0016](../../docs/adr/0016-module-entry-files.md)），由 `package_dependencies_test` 守住。

| 入口 | 給誰 | 匯出（`lib/src/` 下） |
| --- | --- | --- |
| `lib/ledger_cards.dart` | App 的 `lib` | `model/card_book.dart` |
| `lib/feature.dart` | App 的組裝點 `app/modules.dart` | `feature/cards_looks.dart`、`feature/cards_module.dart` |
| `lib/testing.dart` | 模組外的測試（App 的 `lib` 不用） | `calc/card_summary.dart` |

## 不做什麼

- 卡片怎麼出帳是 `ledger_accounts` 的 `BillingPolicy`（由 App 提供）；繳卡費與分期入帳在 App 的記一筆。
