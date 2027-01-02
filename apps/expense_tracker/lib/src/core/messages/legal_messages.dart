import 'package:design/words/words.dart';

import 'backup_messages.dart';

/// What 設定 › 關於 › 開源授權 says: the app's own license (GPL-3.0 with
/// its additional permission), that it comes with no warranty, and where
/// its source is; then the components by their kind of license.
abstract final class LicenseWords {
  static const title = '開源授權';
  static const detail = 'GPL-3.0 與第三方元件';

  /// Where the source, the license and the privacy policy are.
  static const repository = 'https://github.com/swz0103/ExpenseTracker-V2';

  /// The name the app's own license is listed under.
  static const appPackage = '${Words.appName}（ExpenseTracker-V2）';

  /// The card at the top: GPL-3.0's "appropriate legal notices" (section
  /// 0): the license, that it may be passed on, and no warranty; the
  /// whole text and the source are the two buttons under it.
  static const own = '${Words.appName}是自由軟體';
  static const ownDetail = '可依 GPL-3.0（含附加許可）再發布或修改；不提供任何擔保';
  static const wholeText = '授權全文';
  static const copySource = '複製原始碼網址';
  static const sourceCopied = '已複製原始碼的網址';

  /// The head over the components, and what is said when they cannot be
  /// read.
  static const components = '第三方元件';
  static const unread = '讀不到元件清單，請重新打開 App';
}

/// The kinds of license a component comes under, as their texts tell:
/// the first whose [mark] a text holds.
enum LicenseKind {
  gpl('GPL', 'GNU GENERAL PUBLIC LICENSE'),
  apache('Apache 2.0', 'Apache License'),
  mozilla('MPL 2.0', 'Mozilla Public License'),
  font('OFL（字型）', 'SIL OPEN FONT LICENSE'),
  bsd('BSD', 'Redistribution and use in source and binary forms'),
  mit('MIT', 'Permission is hereby granted, free of charge'),
  other('其他', '');

  const LicenseKind(this.label, this.mark);

  final String label;
  final String mark;

  /// The kind of [texts], a component's: that of the first text that
  /// tells one.
  static LicenseKind of(Iterable<String> texts) {
    for (final text in texts) {
      final flat = text.replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
      for (final kind in values) {
        if (kind != other && flat.contains(kind.mark.toLowerCase())) {
          return kind;
        }
      }
    }
    return other;
  }
}

/// A line of 資料與隱私: its [title], the one thing that matters of it
/// ([gist]), and the whole ([told]) for who taps it.
enum PrivacyItem {
  book('帳本', '加密存在 App 裡', [
    '帳本以 SQLCipher（AES-256）加密，存在 App 自己的資料夾；沒有帳號、沒有伺服器，開發者收不到你的任何資料',
  ]),
  tracking('追蹤', '沒有', ['沒有廣告、分析或追蹤程式，也沒有當機回報服務']),
  diagnostics('診斷紀錄', '不會自動送出', ['只存在手機上，已去掉名稱、備註與金額；只有你按「複製」或「下載」才會離開 App']),
  prices('收盤價與匯率', '只帶股票代號、幣別', [
    '證交所、櫃買中心（有持股時）、匯率網站 Frankfurter（有外幣帳戶時，抓不到才改問期交所）；每天的收盤價與匯率都一次抓全部',
    '收盤後清單還沒有當天的收盤價時，會帶著那幾檔的代號查證交所的基本市況報導；問到就不再問，沒有的話同一個交易日最多再問兩次',
    '打開某一檔的走勢圖，或剛買進而清單裡沒有它時，會帶著它的代號查月報或年報',
    '打開或回到「匯率」時抓現在與最近幾天的匯率，每個人問的都一樣；點進某個幣別的走勢時，會帶著那個幣別查一年的匯率。輸入的金額不送出',
    '「匯率」的即時匯率來自即匯站 RTER.info（tw.rter.info），由 App 換算成新台幣；'
        '依 CC BY-SA 3.0 台灣授權使用（creativecommons.org/licenses/by-sa/3.0/tw）',
    '每年 11 月起向證交所抓一次下一年的休市日；在「過往投資」選股票或匯入，或「通知匣」的股票交易要對代號時，抓全部股票的名稱。每個人拿到的都一樣',
  ]),
  lottery('發票中獎號碼', '只下載', ['帳本裡有發票、或打開「發票對獎」時，從財政部下載最近六期的號碼；不送出你的發票，對獎在手機上做']),
  updates('檢查新版', '只下載', [
    '從 GitHub 安裝的版本才有：從 GitHub 讀版本資訊、下載安裝檔，不送帳本內容',
    '關閉「自動檢查新版本」後，只在打開「關於」時查',
  ]),
  drive('Google 雲端硬碟備份', '預設關 · 上傳加密後的備份', [
    '上傳到你雲端硬碟的「${BackupWords.driveFolder}」資料夾',
    '只留最近 5 份，較舊的移到雲端硬碟的垃圾桶',
  ]),
  system('Android 系統備份', '加密後的帳本，不含照片', ['手機開了 Google 備份時，由 Android 帶走一份']),
  calendar('Google 日曆', '預設關 · 寫入卡名與項目名稱', [
    '把卡名、定期交易名稱與扣款帳戶或入帳帳戶名寫進你選的日曆；Google 帳戶的日曆會同步到 Google',
    '金額預設不寫',
  ]),
  scan('掃描電子發票', '在手機上辨識', ['由手機上的 Google Play 服務辨識']),
  notices('讀刷卡通知', '預設關 · 不連網', [
    '只留下國泰世華的刷卡通知：金額、時間、店名、卡號末四碼；讀不懂的留原文',
    '存進加密的帳本，不送給任何人；到手機的「通知存取權」可以關掉',
  ]),
  mail('從 Gmail 帶入', '預設關 · 只讀你打開的幾種信', [
    '從 GitHub 安裝的版本才有：只向 Google 找國泰世華的消費彙整信和帳單、財政部的載具信、國泰證券的日對帳單（丟掉的也找），'
        '在手機上讀；其他信都不打開，也不寄信、刪信',
    '留下金額、時間、店名、卡號末四碼與消費類別，發票留品項與號碼，存進加密的帳本；讀不懂的留那一筆的原文，信本身不留',
    '證券對帳單要另外打開：留下每一筆的日期、股票、股數、單價、金額、手續費與交易稅，都等你按才入帳；'
        '姓名、帳號與委託書號不留，PDF 只在手機上打開',
    '帳單與對帳單的密碼要你自己輸入，分開加密，只存在這支手機，不進備份、不送出；按「不讀帳單」「不讀對帳單」或「停止讀信」就刪掉',
    '「停止讀信」後不再讀，並撤銷 Google 的授權；雲端硬碟備份還連著時授權會留著，兩個都停用才撤銷',
  ]),
  statements('匯入對帳單', '不連網 · 密碼不存', [
    '你選的對帳單在手機上讀，只留下你勾選的每一筆；姓名與帳號不留，App 手上的那份讀完就刪掉',
    '密碼只用來打開這一次，不存下來',
  ]),
  deletePhone('手機上的帳本與照片', '解除安裝就刪掉', ['App 自己留的備份也一起刪掉']),
  deleteFolder('手機資料夾裡的備份', '要自己刪', [
    '解除安裝後仍在：請刪掉那裡的「${BackupWords.phoneNameStart}*.etbk」',
  ]),
  deleteDrive('雲端硬碟裡的備份', '要自己刪', [
    '不再備份時，已上傳的會留著：請到 Google 雲端硬碟刪除「${BackupWords.driveFolder}」資料夾',
  ]),
  deleteSystem('Android 留的備份', '在手機設定刪除', ['在手機的 Google 備份設定裡刪除']),
  deleteCalendar('日曆裡的事件', '按「不再同步」', ['未來的事件會刪掉，過去的留在日曆裡']);

  const PrivacyItem(this.title, this.gist, this.told);

  final String title;
  final String gist;
  final List<String> told;
}

/// What 設定 › 關於 › 資料與隱私 says: docs/privacy.md, shortened. Each
/// line here ([PrivacyItem]) is in that document as well; change both
/// together.
abstract final class PrivacyWords {
  static const title = '資料與隱私';
  static const detail = '資料存在哪裡、哪些功能會連網';

  /// The card at the top: what it all comes to.
  static const gist = '帳本只在這支手機';
  static const gistDetail = '加密存放，開發者收不到';

  /// The full policy on GitHub, and the button that copies its address.
  static const policyUrl =
      '${LicenseWords.repository}/blob/main/docs/privacy.md';
  static const copyLink = '複製完整政策的網址';
  static const linkCopied = '已複製隱私權政策的網址';

  /// The groups, each a heading and its lines.
  static const sections = <(String, List<PrivacyItem>)>[
    (
      '留在手機上',
      [PrivacyItem.book, PrivacyItem.tracking, PrivacyItem.diagnostics],
    ),
    (
      '會連網的功能',
      [
        PrivacyItem.prices,
        PrivacyItem.lottery,
        PrivacyItem.updates,
        PrivacyItem.drive,
        PrivacyItem.system,
        PrivacyItem.calendar,
        PrivacyItem.scan,
      ],
    ),
    ('讀進來的', [PrivacyItem.notices, PrivacyItem.mail, PrivacyItem.statements]),
    (
      '刪除資料',
      [
        PrivacyItem.deletePhone,
        PrivacyItem.deleteFolder,
        PrivacyItem.deleteDrive,
        PrivacyItem.deleteSystem,
        PrivacyItem.deleteCalendar,
      ],
    ),
  ];
}
