import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show Tristate;

import 'package:design/page_zoom.dart';
import 'package:design/search_box.dart' show searchPause;
import 'package:design/theme.dart';
import 'package:expense_tracker/src/app/demo/preview_services.dart';
import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/app/demo/seed_lottery.dart';
import 'package:expense_tracker/src/app/platform_services.dart';
import 'package:expense_tracker/src/app/saved_choices.dart';
import 'package:expense_tracker/src/app/shell.dart';
import 'package:expense_tracker/src/app/start_steps.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/backup/model/backup_manager.dart';
import 'package:expense_tracker/src/features/backup/model/backup_settings.dart';
import 'package:expense_tracker/src/features/backup/model/phone_backup.dart';
import 'package:expense_tracker/src/features/overview/model/overview_blocks.dart';
import 'package:expense_tracker/src/features/overview/ui/sections/start_section.dart';
import 'package:expense_tracker/src/features/reminders/model/calendar_sync.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'built_places.dart';
import 'captures.dart';
import 'fake_calendar.dart';
import 'fake_folder.dart';
import 'large_book.dart';
import 'past_book.dart';
import 'period.dart';
import 'place.dart';
import 'recap_book.dart';
import 'review_book.dart';

export 'place.dart';

/// Every page of the app and how to reach it, for the layout check
/// (layout_*_test.dart) and the screenshots (tool/screenshots).

/// The app's own fonts, so words take the room they take on a phone.
Future<void> loadFonts() async {
  for (final (family, files) in const [
    ('Nunito', ['Nunito-Medium', 'Nunito-Bold', 'Nunito-ExtraBold']),
    ('NotoSansTC', ['NotoSansTC-Medium', 'NotoSansTC-ExtraBold']),
  ]) {
    final loader = FontLoader(family);
    for (final file in files) {
      final bytes = File('fonts/$file.ttf').readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  }
}

/// The places and how to reach them, each step what a screen reader calls
/// the thing to press ([go]); a card that also holds a switch named as it
/// is is reached by its own words, so the switch is not pressed instead.
const places = <(String, List<String>)>[
  ('首頁', []),
  ('搜尋', ['~搜尋']),
  // 家 is in a merchant and a recurring item, 每 in a setting too.
  ('搜尋 結果', ['~搜尋', '=家']),
  ('搜尋 含設定', ['~搜尋', '=每']),
  ('搜尋 一種', ['~搜尋', '=家', '^紀錄 ']),
  ('搜尋 這種沒有', ['~搜尋', '=超市', '定期交易 0']),
  ('搜尋 找不到', ['~搜尋', '=沒有這種東西']),
  ('紀錄', ['紀錄']),
  ('檢視紀錄', ['紀錄', '週末點心']),
  ('編輯紀錄', ['紀錄', '週末點心', '編輯']),
  ('紀錄 搜尋', ['紀錄', '~搜尋紀錄', '=家']),
  ('紀錄 信用卡', ['紀錄', '信用卡']),
  ('篩選', ['紀錄', '~篩選']),
  ('紀錄 上個月', ['紀錄', '<']),
  ('紀錄 選月份', ['紀錄', '2026 年 10 月']),
  ('選日期區間', ['紀錄', '~篩選', '自訂']),
  ('帳戶', ['帳戶']),
  ('淨資產走勢', ['帳戶', '淨資產走勢']),
  ('淨資產 改目標', ['帳戶', '淨資產走勢', '改目標']),
  ('信用卡', ['帳戶', '日常信用卡']),
  ('編輯信用卡', ['帳戶', '日常信用卡', '編輯']),
  ('新增帳戶', ['帳戶', '新增']),
  ('新增信用卡 有欠款', ['帳戶', '新增', '信用卡', '目前欠款', '5', '0', '0', '0', '完成']),
  ('帳戶 卡片顏色', ['帳戶', '新增', '@卡片顏色']),
  ('帳戶 更多圖示', ['帳戶', '新增', '@更多圖示']),
  ('排序帳戶', ['帳戶', '排序']),
  ('更多', ['更多']),
  ('報表 收支', ['更多', '財務報表']),
  ('報表 分類', ['更多', '財務報表', '分類']),
  ('報表 比較', ['更多', '財務報表', '比較']),
  ('報表 習慣', ['更多', '財務報表', '習慣']),
  ('投資 持股', ['更多', '投資與股息']),
  ('投資 股息', ['更多', '投資與股息', '股息']),
  ('一檔持股', ['更多', '投資與股息', '台積電']),
  ('代墊與借貸', ['更多', '代墊與借貸']),
  ('貸款', ['更多', '代墊與借貸', '車貸']),
  ('代墊對象', ['更多', '代墊與借貸', '代墊朋友']),
  ('幫某人付錢', ['更多', '代墊與借貸', '幫某人付錢']),
  ('新增貸款', ['更多', '代墊與借貸', '~新增貸款']),
  ('編輯貸款', ['更多', '代墊與借貸', '車貸', '編輯']),
  ('預算管理', ['更多', '預算管理']),
  ('預算 選月份', ['更多', '預算管理', '2026 年 10 月']),
  ('預算 上個月', ['更多', '預算管理', '<']),
  ('預算 編輯', ['更多', '預算管理', '居家生活']),
  ('總預算 編輯', ['更多', '預算管理', '~改總預算']),
  ('總預算 不算進去的分類', ['更多', '預算管理', '~改總預算', '不算進去的分類']),
  ('存錢目標', ['更多', '存錢目標']),
  ('一個目標', ['更多', '存錢目標', '東京旅行']),
  ('一個目標 結束', ['更多', '存錢目標', '二手相機']),
  ('新增目標', ['更多', '存錢目標', '~新增目標']),
  ('目標 換圖示', ['更多', '存錢目標', '~新增目標', '@換圖示']),
  ('編輯目標', ['更多', '存錢目標', '東京旅行', '~更多選項', '編輯']),
  ('定期交易', ['更多', '定期交易']),
  ('定期交易 全部項目', ['更多', '定期交易', '全部項目']),
  ('編輯定期交易', ['更多', '定期交易', '全部項目', 'Netflix']),
  ('定期交易 重複', ['更多', '定期交易', '全部項目', 'Netflix', '^每月 5 日']),
  ('定期交易 重複 每週', ['更多', '定期交易', '全部項目', 'Netflix', '^每月 5 日', '每週']),
  ('定期交易 其他設定', ['更多', '定期交易', '全部項目', 'Netflix', '其他設定']),
  ('定期交易 已暫停', ['更多', '定期交易', '已暫停']),
  ('分類', ['更多', '分類']),
  ('編輯分類', ['更多', '分類', '居家生活']),
  ('新增分類', ['更多', '分類', '新增']),
  ('分類 換圖示', ['更多', '分類', '居家生活', '@換圖示']),
  ('新增子分類', ['更多', '分類', '居家生活', '^子分類']),
  ('標籤與商家', ['更多', '標籤與商家']),
  ('往年的標籤', ['更多', '標籤與商家', '看 2025 年的標籤']),
  ('全部商家', ['更多', '標籤與商家', '看全部']),
  ('商家 依金額', ['更多', '標籤與商家', '金額']),
  ('找標籤和商家', ['更多', '標籤與商家', '~搜尋標籤和商家']),
  ('一個標籤', ['更多', '標籤與商家', '#家用']),
  ('一個商家', ['更多', '標籤與商家', '星巴克']),
  ('商家改名', ['更多', '標籤與商家', '星巴克', '~更多選項', '改名']),
  ('設定', ['更多', '設定']),
  ('匯入與匯出', ['更多', '設定', '匯入與匯出']),
  ('匯入 CSV', ['更多', '設定', '匯入與匯出', 'CSV 檔案']),
  ('關於', ['更多', '設定', '關於']),
  ('資料與隱私', ['更多', '設定', '關於', '資料與隱私']),
  ('開源授權', ['更多', '設定', '關於', '開源授權']),
  ('通知與提醒', ['更多', '設定', '通知與提醒']),
  ('到期提醒', ['更多', '設定', '通知與提醒', '每天 08:00']),
  ('預算提醒', ['更多', '設定', '通知與提醒', '用到幾成時']),
  ('每日記帳', ['更多', '設定', '通知與提醒', '每天 21:00']),
  ('選提醒時間', ['更多', '設定', '通知與提醒', '每天 21:00', '@提醒時間']),
  ('安全', ['更多', '設定', '安全']),
  ('外觀與操作', ['更多', '設定', '外觀與操作']),
  ('外觀', ['更多', '設定', '外觀與操作', '外觀']),
  ('桌面小工具', ['更多', '設定', '外觀與操作', '桌面小工具']),
  ('首頁區塊', ['更多', '設定', '外觀與操作', '首頁區塊']),
  ('券商手續費', ['更多', '投資與股息', '~券商手續費']),
  ('最近刪除', ['更多', '設定', '最近刪除']),
  ('備份與還原', ['更多', '設定', '沒有自動備份']),
  ('記一筆', ['~記一筆']),
  ('記一筆 收入', ['~記一筆', '收入']),
  ('記一筆 轉帳', ['~記一筆', '轉帳']),
  ('記一筆 投資', ['~記一筆', '^投資']),
  ('記一筆 賣出', ['~記一筆', '^投資', '賣出']),
  ('記一筆 賣出 填好', [..._selling, '手續費']),
  ('記一筆 買進 超過餘額', _buying),
  ('記一筆 分割', ['~記一筆', '^投資', '股息', '配股、二代健保、備註', '分割']),
  ('記一筆 全部標的', ['~記一筆', '^投資', '@全部標的']),
  ('記一筆 展開', ['~記一筆', '商家、標籤、備註']),
  ('記一筆 代墊', ['~記一筆', '代墊']),
  ('記一筆 選帳戶', ['~記一筆', '日常銀行']),
  ('記一筆 選日期', ['~記一筆', '今天']),
  ('記一筆 全部分類', ['~記一筆', '全部']),
  ('記一筆 計算機', ['~記一筆', '~金額']),
  ('定期交易 已入帳', ['更多', '定期交易', '已入帳']),
];

/// 記一筆 with 100 shares to sell at 900 each.
const _selling = [
  ...['~記一筆', '^投資', '賣出', '1', '0', '0'],
  ...['成交價', '9', '0', '0'],
];

/// 記一筆 with 900,000 shares to buy at 900 each, more than the account has
/// money for.
const _buying = [
  ...['~記一筆', '^投資', '9', '0', '0', '0', '0', '0'],
  ...['成交價', '9', '0', '0'],
];

/// More places, reached on [reviewLedger] with a password, a fingerprint,
/// a phone with a calendar to link: what the demo ledger has none of.
const reviewPaths = <(String, List<String>)>[
  // The refund is on 10/3, last week of the review book's 10/8: its
  // week is opened first (紀錄 folds the weeks before this one).
  ('紀錄 預定與退款', ['紀錄', '10/1 – 10/3']),
  ('檢視預定', ['紀錄', '朋友聚餐訂位']),
  ('檢視退款', ['紀錄', '10/1 – 10/3', '退款']),
  ('預算 預估', ['更多', '預算管理']),
  ('信用卡 順延', ['帳戶', '國慶信用卡']),
  // Its last bill is paid: the one under way leads.
  ('信用卡 已繳清', ['帳戶', '旅遊信用卡']),
  // Owing since it was added: how much of it its last bill asks.
  ('編輯信用卡 本期應繳', ['帳戶', '國慶信用卡', '編輯']),
  ('券商帳戶', ['帳戶', '永豐證券']),
  ('編輯券商帳戶', ['帳戶', '永豐證券', '編輯']),
  ('記一筆 買進', ['~記一筆', '^投資']),
  ('設定 通知與提醒', ['更多', '設定', '通知與提醒']),
  ('設定 安全', ['更多', '設定', '安全']),
];

/// [reviewPaths] on [reviewLedger], with its keys and calendar.
final reviewPlaces = reviewPlacesOn(reviewLedger);

/// [reviewPaths] on [book] (a [reviewLedger], as is or with more on it),
/// with the review book's keys and calendar; each name starts with
/// `review: `.
List<Place> reviewPlacesOn(Ledger Function() book) => [
  for (final (name, taps) in reviewPaths)
    Place('review: $name', (tester, look) async {
      final dir = Directory.systemTemp.createTempSync('places-');
      addTearDown(() => dir.deleteSync(recursive: true));
      await showAs(
        tester,
        look,
        book: book(),
        keys: ReviewKeys(),
        calendar: CalendarSync(FakeCalendars(), dir),
      );
      // Scrolled to where needed: with large text a name takes more
      // lines, and an entry further down the list lies past
      // the first screen.
      await go(tester, taps, scroll: true);
    }),
];

/// The [paths], those of [places] unless given, on [book], the demo
/// ledger unless given.
List<Place> placesOn([
  Ledger Function()? book,
  List<(String, List<String>)> paths = places,
]) => [
  for (final (name, taps) in paths)
    Place(name, (tester, look) async {
      await showAs(tester, look, book: book?.call());
      // Scrolled to where needed: with large text a name takes more
      // lines, and an entry further down the list lies past
      // the first screen.
      await go(tester, taps, scroll: true);
    }),
];

/// 首頁 in a month's first days, and the cards of 月結回顧 it leads to
/// ([recapLedger]): the demo's own day is past them.
const recapPaths = <(String, List<String>)>[
  ('首頁 月初', []),
  ('月結回顧', ['9 月回顧']),
  ('月結回顧 最多花在', ['9 月回顧', '~下一張']),
  ('月結回顧 最常去', ['9 月回顧', '~下一張', '~下一張']),
  ('月結回顧 跟上月比', ['9 月回顧', '~下一張', '~下一張', '~下一張']),
  ('月結回顧 目標', ['9 月回顧', '~下一張', '~下一張', '~下一張', '~下一張']),
];

/// 發票對獎 on the demo with invoices ([previewLedger]): a draw two of
/// them won, the ones that did not, one still to come, one with no
/// numbers, and the form they are typed in.
const lotteryPaths = <(String, List<String>)>[
  ('發票對獎', ['更多', '發票對獎']),
  ('發票對獎 沒中的', ['更多', '發票對獎', '沒中的 3 張']),
  ('發票對獎 怎麼領', ['更多', '發票對獎', '怎麼領']),
  ('發票對獎 中獎號碼', ['更多', '發票對獎', '中獎號碼']),
  ('發票對獎 還沒開獎', ['更多', '發票對獎', '>']),
  ('發票對獎 沒中', ['更多', '發票對獎', '<']),
  ('發票對獎 沒有號碼', ['更多', '發票對獎', '<', '<']),
  ('發票對獎 輸入號碼', ['更多', '發票對獎', '<', '<', '自己輸入']),
];

/// 匯率 with the preview's made-up rates: a sum of NT$ and one of yen, the
/// places to pick from, one looked for, and a currency's line.
const ratePaths = <(String, List<String>)>[
  ('匯率', ['更多', '匯率']),
  ('匯率 換成台幣', ['更多', '匯率', '~對調']),
  ('匯率 選國家', ['更多', '匯率', '新增']),
  ('匯率 找國家', ['更多', '匯率', '新增', '~找國家', '=克朗']),
  ('匯率 走勢', ['更多', '匯率', '走勢']),
];

/// The page of an account in another currency, which opens 匯率, on
/// [foreignLedger].
const foreignPaths = <(String, List<String>)>[
  ('外幣帳戶', ['帳戶', '美元帳戶']),
];

/// The demo ledger with an account in dollars, as the demo keeps all of
/// its own in NT\$.
Ledger foreignLedger() => demoLedger()
  ..accountCommands.addAccount(
    const Account('usd', '美元帳戶', AccountKind.bank, 0, currency: 'USD'),
  )
  ..accountCommands.setBalance('usd', 128050);

/// The demo with the trades of two days heard of: a buy, a sale on the
/// same day, one of a stock the book does not know, one it does not hold
/// so many of, and one left out.
Ledger tradesLedger() {
  final ledger = demoLedger();
  final name = ledger.holding('0050')!.name;
  Capture heard(String id, {String? code, int day = 1}) => tradedOf(
    id,
    on: DateTime.utc(2026, 10, day),
    name: name,
    code: code,
    settles: DateTime.utc(2026, 10, 5),
  );
  // Exception to undo rule: the book as the place opens on it.
  ledger.captureCommands
    ..hear([
      heard('a.0', code: '0050'),
      tradedOf(
        'a.1',
        on: DateTime.utc(2026, 10, 1),
        sell: true,
        name: name,
        code: '0050',
        shares: 12,
        price: 1234.5,
        amount: 14814,
        fee: 1,
        tax: 14,
        settles: DateTime.utc(2026, 10, 5),
      ),
      tradedOf(
        'b.0',
        on: DateTime.utc(2026, 9, 30),
        name: '示範精選高股息',
        code: null,
        unverified: true,
        settles: DateTime.utc(2026, 10, 2),
      ),
      tradedOf(
        'b.1',
        on: DateTime.utc(2026, 9, 30),
        sell: true,
        name: '示範海運',
        code: '9903',
        agrees: false,
        settles: DateTime.utc(2026, 10, 2),
      ),
      heard('c.0', code: '0050', day: 2),
    ])
    ..ignore(['c.0']);
  return ledger;
}

/// 通知匣 on the demo with a bank's notices read ([previewLedger]): what
/// waits, a card to be told, one opened to be changed before it is
/// booked, one no reader could read, those done with, and what is said
/// before the phone's settings are opened, and before Google's screens.
const capturePaths = <(String, List<String>)>[
  ('首頁 有刷卡通知', []),
  ('紀錄 有刷卡通知', ['紀錄']),
  ('檢視紀錄 從通知來的', [..._booked, 'UBER *TRIP']),
  ('編輯紀錄 從通知來的', [..._booked, 'UBER *TRIP', '編輯']),
  ('通知匣', [_inbox]),
  ('通知匣 選卡片', [_inbox, '選卡片']),
  ('通知匣 記一筆', [_inbox, 'UBER *TRIP']),
  ('通知匣 讀不懂的', [_inbox, '國泰世華通知']),
  ('通知匣 電子發票 選帳戶', [_inbox, '選帳戶']),
  ('通知匣 電子發票 全部', [_inbox, '選帳戶', '^隨身現金', '看全部 9 筆']),
  ('通知匣 處理過的', [_inbox, '處理過的']),
  ('自動帶入', _carried),
  ('刷卡自動入帳 開著', [..._carried, '刷卡自動入帳']),
  ('讀刷卡通知', [..._carried, ..._turnOn]),
  ('從 Gmail 帶入', [..._carried, '從 Gmail 帶入']),
  ('從 Gmail 帶入 未經驗證', [..._carried, '從 Gmail 帶入', '出現「未經驗證」的畫面？']),
  ('從 Gmail 帶入 開著', [..._carried, '從 Gmail 帶入', '連結 Gmail', '從 Gmail 帶入']),
  ('信用卡帳單 密碼', [..._carried, '從 Gmail 帶入', '連結 Gmail', '從 Gmail 帶入', '信用卡帳單']),
  ('證券對帳單 密碼', [..._carried, '從 Gmail 帶入', '連結 Gmail', '從 Gmail 帶入', '證券對帳單']),
];
const _inbox = '~通知匣，14 筆待處理';

/// A broker's trades waiting in 通知匣 ([tradesLedger]): on the last
/// account or one still to be picked, a stock to be told, and those done
/// with.
const tradePaths = <(String, List<String>)>[
  ('通知匣 股票交易', [_trades]),
  ('通知匣 股票交易 選帳戶', [_trades, '選帳戶']),
  ('通知匣 股票交易 選好帳戶', [_trades, '選帳戶', '^隨身現金']),
  ('通知匣 股票交易 選股票', [_trades, '選帳戶', '^隨身現金', '買進 示範精選高股息']),
  ('通知匣 股票交易 處理過的', [_trades, '處理過的']),
];
const _trades = '~通知匣，4 筆待處理';
const _carried = ['更多', '設定', '匯入與匯出'];

/// To 紀錄, with those ticked booked.
const _booked = [_inbox, '入帳 2 筆', '~返回', '紀錄'];

/// Turned off, then asked to be turned on: the longer of the two.
const _turnOn = ['讀刷卡通知', '去關閉', '讀刷卡通知'];

/// Every place, to check: the paths of [places] on the demo ledger, the
/// paths of [recapPaths] on [recapLedger], those of [lotteryPaths],
/// [ratePaths] and [capturePaths] on [previewLedger], those of
/// [foreignPaths] on [foreignLedger], those of [tradePaths] on
/// [tradesLedger], those of [pastPaths] on
/// [pastLedger] and its [pastImports], the paths of
/// [reviewPaths] on [reviewLedger], 總覽 of a new book with its first
/// steps ([newBookPlace]), the people who owe nothing ([settledPlace]),
/// and what is built where it stands ([builtPlaces]).
final allPlaces = <Place>[
  ...placesOn(),
  ...placesOn(recapLedger, recapPaths),
  ...placesOn(previewLedger, lotteryPaths),
  ...placesOn(previewLedger, ratePaths),
  ...placesOn(foreignLedger, foreignPaths),
  ...placesOn(previewLedger, capturePaths),
  ...placesOn(tradesLedger, tradePaths),
  ...placesOn(pastLedger, pastPaths),
  ...pastImports,
  ...reviewPlaces,
  newBookPlace,
  everyBlockPlace(demoLedger),
  settledPlace,
  ...builtPlaces,
];

/// A book as a new one starts: cash and a bank account at 0, the first
/// categories, nothing recorded.
Ledger newLedger() => Ledger(
  today: DateTime.utc(2026, 10, 4),
  accounts: const [
    Account('cash', '現金', AccountKind.cash, 0),
    Account('bank', '銀行帳戶', AccountKind.bank, 0),
  ],
  categories: starterCategories(),
  entries: const [],
  holdings: const [],
  budgets: const [],
  recurring: const [],
);

/// A phone that can back up into a folder, none chosen yet.
PhoneBackup noFolderYet(BackupSettings settings) => PhoneBackup(
  FakeFolder(),
  settings,
  withBackup: (use) async {},
  revision: () => 1,
  ledger: 'L1',
);

/// 首頁 of a [newLedger]: the first steps over the rest and
/// 開始使用 under it, which no other book shows, as each has entries
/// from long ago; on a phone that can back up, so all four are listed.
final newBookPlace = Place('首頁 新帳本', (tester, look) async {
  await showAs(tester, look, book: newLedger(), phone: noFolderYet);
  expect(find.byType(StartSteps), findsOneWidget);
  expect(find.byType(StartSection), findsOneWidget);
});

/// 首頁 of [book] with every block on, those it leaves out until asked for
/// too (投資行情, 財務分布, 收支對照).
Place everyBlockPlace(Ledger Function() book) =>
    Place('首頁 全部區塊', (tester, look) async {
      await showAs(tester, look, book: book(), everyBlock: true);
    });

/// 代墊與借貸's people who owe nothing now: the demo ledger's one person
/// owes, so on a book where they paid it all back.
final settledPlace = Place('代墊 已結清', (tester, look) async {
  final book = demoLedger();
  book.entryCommands.add(
    TransferDrafts.between(
      id: 'paid-back',
      date: book.today,
      from: 'lent',
      to: 'bank',
      amount: book.balanceService.balance('lent'),
    ),
  );
  await showAs(tester, look, book: book);
  await go(tester, const ['更多', '代墊與借貸', '已結清 1 人'], scroll: true);
});

/// The paths of [places] and [reviewPaths] again, on their books with
/// figures of eight and nine digits and a long category name added
/// ([withLarge]): what a large book shows on every page that shows the
/// book.
final largePlaces = <Place>[
  ...placesOn(largeLedger),
  everyBlockPlace(largeLedger),
  ...reviewPlacesOn(() => withLarge(reviewLedger())),
];

/// [largePlaces] with 隱藏金額 on: every figure is dots, far narrower than
/// a large book's nine digits, so the cards and the mosaic may be laid
/// out another way than with the amounts shown.
final largeHiddenPlaces = <Place>[
  ...placesOn(() => largeLedger()..amounts.toggle()),
  everyBlockPlace(() => largeLedger()..amounts.toggle()),
  ...reviewPlacesOn(() => withLarge(reviewLedger())..amounts.toggle()),
];

/// The demo ledger's app, [width] wide and [height] high, with the text
/// at [text], and motion turned off when [still]; [key] wraps it, such as
/// to take a picture of it. With [everyBlock], 首頁 shows the blocks it
/// leaves out until asked for too. [built] and [settled], when given, time the
/// first frame and the settling after it apart.
Future<void> show(
  WidgetTester tester,
  double width,
  double text, {
  double height = 2800,
  Key? key,
  Ledger? book,
  bool still = false,
  bool everyBlock = false,
  TextScaler? scaler,
  BackupManager? keys,
  CalendarSync? calendar,
  PhoneBackup Function(BackupSettings settings)? phone,
  Stopwatch? built,
  Stopwatch? settled,
}) async {
  final preferences = SavedChoices();
  if (everyBlock) {
    preferences.overview.overviewSet([
      for (final block in OverviewBlock.values) block.name,
    ]);
  }
  final ledger = book ?? demoLedger();
  final stand = previewServices(preferences, ledger: () => ledger);
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    RepaintBoundary(
      key: key,
      child: MaterialApp(
        // A new app each time: nothing left open from the last place.
        key: UniqueKey(),
        debugShowCheckedModeBanner: false,
        theme: appTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: scaler ?? TextScaler.linear(text),
            disableAnimations: still,
          ),
          child: PageZoom(child: child!),
        ),
        // As in the web preview, with its stand-ins for notifications
        // and screen hiding, so those pages and panels are checked too.
        home: AppShell(
          ledger: ledger,
          services: PlatformServices(
            preferences: preferences,
            notifier: stand.notifier,
            privacy: stand.privacy,
            market: stand.market,
            backupManager: keys ?? stand.backupManager,
            captures: stand.captures,
            rates: stand.rates,
            calendar: calendar,
            phone: phone?.call(preferences.backup),
          ),
        ),
      ),
    ),
  );
  built?.stop();
  settled
    ?..reset()
    ..start();
  await tester.pumpAndSettle();
  settled?.stop();
}

/// [show] as [look] says, its book's amounts hidden when asked: how every
/// place opens the app, so none is left out of what is checked of a look.
Future<void> showAs(
  WidgetTester tester,
  Look look, {
  Ledger? book,
  bool everyBlock = false,
  BackupManager? keys,
  CalendarSync? calendar,
  PhoneBackup Function(BackupSettings settings)? phone,
}) => show(
  tester,
  look.width,
  look.text,
  height: look.height,
  still: look.still,
  scaler: look.scaler,
  book: look.on(book ?? demoLedger()),
  everyBlock: everyBlock,
  keys: keys,
  calendar: calendar,
  phone: phone,
);

/// Goes through [taps] as a screen reader user would: each step is what
/// a screen reader calls the thing to press, and pressing it is the
/// screen reader's own tap, so a place a screen reader cannot reach
/// fails here. `@` before the words is the same, kept for paths written
/// so; `~` presses a button by its tooltip instead; `^` takes the last
/// one found, as a sheet over a page that holds the same words; `=` types
/// the words into the page's box and waits for the search to be done; `<`
/// and `>` swipe the page's month or period to the one before or after.
///
/// With [scroll], a step not on the screen is scrolled to, down the page
/// on top, as a screen reader user swipes on: on a large book a demo
/// entry or merchant lies below the first screen of many.
Future<void> go(
  WidgetTester tester,
  List<String> taps, {
  bool scroll = false,
}) async {
  final semantics = tester.ensureSemantics();
  try {
    await _go(tester, taps, scroll: scroll);
  } finally {
    semantics.dispose();
  }
}

/// The node a screen reader calls [words] and can press: named so
/// exactly, or with a name that starts with them (a card read out with
/// its figures), or failing both one that holds them (a row read out
/// with what it is about first). Words that only head a group cannot be
/// pressed, and so are passed over.
SemanticsNode? _named(String words, {required bool last}) {
  final quoted = RegExp.escape(words);
  for (final name in [
    RegExp('^$quoted\$'),
    RegExp('^$quoted'),
    RegExp(quoted),
  ]) {
    final found = find.semantics
        .byPredicate(
          (node) =>
              !node.isMergedIntoParent &&
              name.hasMatch(node.label) &&
              node.getSemanticsData().hasAction(SemanticsAction.tap),
        )
        .evaluate()
        .toList();
    if (found.isNotEmpty) return last ? found.last : found.first;
  }
  return null;
}

Future<void> _go(
  WidgetTester tester,
  List<String> taps, {
  required bool scroll,
}) async {
  for (final step in taps) {
    final last = step.startsWith('^');
    final words = last ? step.substring(1) : step;
    if (words.startsWith('=')) {
      await tester.enterText(find.byType(EditableText), words.substring(1));
      await tester.pump(searchPause);
    } else if (words == '<' || words == '>') {
      await turnPeriod(tester, words == '<' ? -1 : 1);
    } else if (words.startsWith('~')) {
      final button = find.byTooltip(words.substring(1));
      expect(button, findsWidgets, reason: 'no button 「$words」');
      await tester.ensureVisible(button.first);
      await tester.pumpAndSettle();
      await tester.tap(button.first, warnIfMissed: false);
    } else {
      final read = words.startsWith('@') ? words.substring(1) : words;
      var node = _named(read, last: last);
      while (node == null && scroll && await _scrollOn(tester)) {
        node = _named(read, last: last);
      }
      expect(node, isNotNull, reason: 'no 「$read」 a screen reader can press');
      tester.semantics.tap(find.semantics.byPredicate((n) => n == node));
    }
    await tester.pumpAndSettle();
  }
}

/// Scrolls the page on top down by most of a screen; false when it is
/// at its end already, or has nothing to scroll.
Future<bool> _scrollOn(WidgetTester tester) async {
  for (final element in find.byType(Scrollable).evaluate()) {
    final route = ModalRoute.of(element);
    if (route != null && !route.isCurrent) continue;
    final state = (element as StatefulElement).state as ScrollableState;
    final position = state.position;
    if (axisDirectionToAxis(state.axisDirection) != Axis.vertical ||
        position.maxScrollExtent <= 0) {
      continue;
    }
    if (position.pixels >= position.maxScrollExtent) return false;
    position.jumpTo(
      math.min(
        position.pixels + position.viewportDimension * 0.8,
        position.maxScrollExtent,
      ),
    );
    await tester.pumpAndSettle();
    return true;
  }
  return false;
}

/// Whether what a screen reader calls [label] is the one chosen, such as
/// an account among the chips of 記一筆.
bool picked(WidgetTester tester, String label) =>
    tester
        .getSemantics(find.bySemanticsLabel(label))
        .getSemanticsData()
        .flagsCollection
        .isSelected ==
    Tristate.isTrue;
