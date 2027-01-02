/// Words the app says in many places, kept here so each reads the same
/// everywhere and changes in one place: the kinds of money, the actions
/// on a panel, and the names of what a book holds. A page writes
/// `Words.income`, never '收入' itself (`design_rules_test`).
abstract final class Words {
  /// The app's name, as people see it.
  ///
  /// Marks that files, folders and events already carry are written out
  /// apart, and must stay as they are whatever the app is called:
  /// `ReminderMessages.calendarMark`, `AppFiles.cloudCopy`,
  /// `BackupWords.driveFolder` and `BackupWords.phoneNameStart`.
  static const appName = 'Extra 記帳';

  /// How the name of a file the app writes for people starts, before
  /// what it holds: 「Extra記帳-2026-11.csv」. [appName] without its space.
  static const fileNameStart = 'Extra記帳-';

  // The kinds of money.
  static const income = '收入';
  static const expense = '支出';

  /// Spending given back: an income entry that refunds an expense.
  static const refund = '退款';

  /// A market's move, after ▲ or ▼, as Taiwan's brokers say it.
  static const rise = '漲';
  static const fall = '跌';

  /// A gain or a loss on stocks, as a screen reader says it.
  static const earned = '賺';
  static const lost = '賠';
  static const transfer = '轉帳';
  static const dividend = '股息';
  static const investment = '投資';

  /// What was bought before the book, apart from its accounts.
  static const pastInvestments = '過往投資';
  static const fee = '手續費';

  /// The page of what the broker charges, opened from 投資.
  static const brokerFee = '券商手續費';

  /// A loan repayment's interest, its fee.
  static const interest = '利息';
  static const lend = '代墊';

  /// A card's cashback and its annual fee: the tag and the note an entry
  /// of either carries; what it is, is its mark.
  static const reward = '回饋';
  static const annualFee = '年費';

  // What the book is worth: what is held, what is owed, and the two
  // together.
  static const netWorth = '淨資產';
  static const assets = '資產';
  static const debts = '負債';

  // What a book holds.
  static const account = '帳戶';

  /// The entries' tab and its page's title, one name for both.
  static const records = '紀錄';

  /// An account's kind, as its form names the choice, and the two kinds
  /// its pills name short.
  static const accountKind = '類型';
  static const bankKind = '銀行';
  static const walletKind = '支付';
  static const category = '分類';
  static const tag = '標籤';
  static const merchant = '商家';

  /// What comes round by itself, its page's name as well.
  static const recurring = '定期交易';

  /// Writing what waits into the book: a recurring item due, a purchase
  /// of 通知匣.
  static const book = '入帳';

  /// An e-invoice: the tag an invoice entry carries, and the word its
  /// number follows in the note (`invoiceNote`).
  static const invoice = '發票';

  /// The invoices of a carrier: what an import takes and a mail brings.
  static const eInvoices = '電子發票';
  static const receipt = '收據';
  static const date = '日期';
  static const pickDate = '選日期';
  static const amount = '金額';
  static const note = '備註';

  /// What an amount in a foreign currency is worth at home, in NT$: the
  /// form's row, an entry's details and what asks for it. Not the column
  /// of an imported file, which is `homeAmountColumn` (台幣金額).
  static const homeWorth = '折合新台幣';

  // Actions.
  static const cancel = '取消';
  static const delete = '刪除';

  /// What accepts a panel or a pick (完成, never 確定 or 好了).
  static const done = '完成';

  /// What closes a panel that only tells.
  static const gotIt = '知道了';
  static const edit = '編輯';
  static const add = '新增';

  /// What turns the two ends of a transfer, or of an exchange, round.
  static const swap = '對調';

  /// What opens a figure's line over time: 淨資產's, a currency's.
  static const trend = '走勢';

  /// What currencies are worth: the page, and an account's way to it.
  static const rates = '匯率';

  /// The choice that adds a person to lend to or share with, among the
  /// people (once three files' own).
  static const addPerson = '新增對象';

  /// Under a tool that has nothing set yet, such as 預算管理 on 更多.
  static const notSet = '還沒設定';

  /// A card's limit, on its form and on its page.
  static const creditLimit = '信用額度';

  // A page or a card kept as a picture.
  static const savePicture = '存成圖片';
  static const pictureSaved = '已存成圖片';
  static const pictureNotSaved = '沒有存成圖片';

  // The eye that hides every amount.
  static const hideAmounts = '隱藏金額';
  static const showAmounts = '顯示金額';

  /// 存錢目標's name, on its own page and on 月結回顧's card.
  static const savingsGoals = '存錢目標';

  /// The shop gone to most, in 財務報表 and 月結回顧.
  static const mostVisited = '最常去';

  // One period back and on, of 財務報表 and of 發票對獎.
  static const previousPeriod = '上一期';
  static const nextPeriod = '下一期';

  /// The steps on the way to an amount: of 淨資產, of a savings goal.
  static const milestones = '里程碑';
  static const back = '返回';

  /// The ✕ that puts a page's search away, what was typed with it.
  static const closeSearch = '關閉搜尋';

  /// The ✕ in a search box, which empties it.
  static const clearSearch = '清除搜尋';

  /// What writes an entry: the bar's round button, an account's and a
  /// card's action, and an empty list's way on.
  static const record = '記一筆';

  /// What sets an account's balance to the one counted (an account's,
  /// a card's and a loan's action).
  static const reconcile = '對帳';

  /// A thing's settings, and the action that sets one up (a password).
  static const settings = '設定';
  static const password = '密碼';

  /// Bring back what a backup holds, and set a thing back to how it
  /// began (each was written in several places).
  static const restore = '還原';
  static const reset = '重設';

  /// Nothing waits to be charged this month: 總覽's 計畫 and 更多 say it
  /// in the same words.
  static const noDue = '沒有待扣款';

  /// A form's main button (儲存).
  static const save = '儲存';

  /// 復原 with the seconds its note has left, as read out.
  static String undoLeft(int seconds) => '$undo，還有 $seconds 秒';

  /// Over the field of a change to the whole book that cannot be taken
  /// back (confirmation level 3): [word] must be typed first.
  static String typeToGoAhead(String word) => '輸入「$word」才能繼續';

  /// What an estimate is written after: 約 1,200.
  static const about = '約';

  /// Yesterday, as a day is named in a list.
  static const yesterday = '昨天';

  /// Put away, to come back (封存), and brought back (恢復).
  static const archive = '封存';
  static const archivedHead = '已封存';
  static const unarchive = '恢復';

  /// A change just made taken back, from its note (復原).
  static const undo = '復原';

  /// The day after today, as a date is said: 明天.
  static const tomorrow = '明天';

  /// 首頁's card of what is left of this month's budget.
  static const canSpend = '還能花';

  /// 首頁's card of the next recurring item to fall due.
  static const nextDue = '下一筆扣款';

  /// 首頁's card of how the holdings moved on the last close.
  static const marketToday = '投資今日';

  /// How many stocks the day's figure leaves out, their close of the day
  /// not out yet or not had: 2 檔尚未更新. [stocks] is the count with its
  /// unit.
  static String closesLate(String stocks) => '$stocks尚未更新';

  /// What was kept of the income, as a share: 存下 66%.
  static const kept = '存下';

  /// How much more than the income went out, as a share: 多花 50%.
  static const overspent = '多花';

  /// An account with money left, settled into another as it is put away.
  static const settleArchive = '結清封存';

  /// What was owed from the start of the book and is still owed: by a
  /// person, or on a card or loan (its 期初餘額 title).
  static const owedFromStart = '期初欠款';

  /// When such a sum was lent: no day is known for it, so no day and no
  /// age, rather than today's.
  static const owedSinceStart = '期初就欠';

  /// Kept as it is, not archived.
  static const keep = '保留';

  // Leaving a form with changes.
  static const discardAsk = '要捨棄修改嗎？';
  static const discard = '捨棄';
  static const keepEditing = '繼續編輯';

  /// Every one, as a filter's choice (a period, a list); and one picked by
  /// hand (each was written in two modules).
  static const all = '全部';

  // How far back a line over time goes, on its segments.
  static const range1Month = '1月';
  static const range3Months = '3月';
  static const range6Months = '6月';
  static const range1Year = '1年';
  static const custom = '自訂';

  /// A list with nothing in it yet (the app's 紀錄, a loan's payments, an
  /// account a file names).
  static const noRecords = '還沒有紀錄';

  // A trade a statement tells of (過往投資 and 通知匣).
  static const inBook = '帳本裡已經有了';
  static const figuresDiffer = '金額對不起來';
  static const whichStock = '點這裡選是哪一檔';
  static const noTrades = '對帳單裡沒有交易';

  /// A file that could not be written out.
  static const exportFailed = '匯出失敗';

  /// What tries again what failed (opening the book, an upgrade).
  static const retry = '再試一次';

  // Days and months.
  static const today = '今天';
  static const thisWeek = '本週';
  static const previousMonth = '上個月';
  static const nextMonth = '下個月';
  static const pickMonth = '選月份';
  static const backToMonth = '回本月';

  /// What a screen reader says as a page opens on the setting [name]
  /// that search found (`SettingTopic.foundSaid`).
  static String found(String name) => '已找到「$name」';
}
