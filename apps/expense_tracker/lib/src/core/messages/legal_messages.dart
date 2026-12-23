import 'package:design/words/words.dart';

import 'backup_messages.dart';

/// What 設定 › 關於 › 開源授權 says: the app's own license (GPL-3.0 with
/// its additional permission), that it comes with no warranty, and where
/// its source is; Flutter's license page lists the rest.
abstract final class LicenseWords {
  static const title = '開源授權';
  static const detail = '本 App 的 GPL 授權與第三方元件的授權';

  /// Where the source, the license and the privacy policy are.
  static const repository = 'https://github.com/swz0103/ExpenseTracker-V2';

  /// The name the app's own license is listed under.
  static const appPackage = '${Words.appName}（ExpenseTracker-V2）';

  /// Under the app's name on the license page: GPL-3.0's "appropriate
  /// legal notices" (section 0): the license, no warranty, and where a
  /// copy of it and the source are.
  static const legalese =
      '${Words.appName}是自由軟體：你可以依自由軟體基金會發布的 GNU 通用公共授權'
      '條款第 3 版（GPL-3.0），加上允許與 Google Play 服務、ML Kit 等程式庫結合的附加許可，'
      '再發布或修改它。\n\n'
      '本程式不提供任何擔保，也不擔保可售性或適合特定用途；詳見下方「$appPackage」'
      '的授權全文。\n\n'
      '原始碼：$repository';
}

/// What 設定 › 關於 › 資料與隱私 says: docs/privacy.md, shortened. Each
/// line here is in that document as well; change both together.
abstract final class PrivacyWords {
  static const title = '資料與隱私';
  static const detail = '資料存在哪裡、哪些功能會連網';

  /// The full policy on GitHub, and the button that copies its address.
  static const policyUrl =
      '${LicenseWords.repository}/blob/main/docs/privacy.md';
  static const fullPolicy = '完整的隱私權政策：';
  static const copyLink = '複製網址';
  static const linkCopied = '已複製隱私權政策的網址';

  /// The sections, each a heading and its lines.
  static const sections = <(String, List<String>)>[
    (
      '帳本只在這支手機',
      [
        '帳本以 SQLCipher（AES-256）加密，存在 App 自己的資料夾；沒有帳號、沒有伺服器，開發者收不到你的任何資料',
        '沒有廣告、分析或追蹤程式，也沒有當機回報服務',
      ],
    ),
    (
      '會連網的功能',
      [
        '收盤價與匯率：證交所、櫃買中心（有持股時）、臺灣銀行（有外幣帳戶時）。每天的收盤價一次抓全部；'
            '打開某一檔的走勢圖時，或某一檔當天抓不到收盤價時，App 會自動帶著那一檔的代號查月報或年報；'
            '月報也沒有、或只有舊價時，再帶著代號問證交所的基本市況報導。',
        '發票中獎號碼：帳本裡有發票、或打開「發票對獎」時，從財政部下載最近六期的號碼；只下載，不送出你的發票，對獎在手機上做',
        '檢查新版（從 GitHub 安裝的版本）：從 GitHub 讀版本資訊、下載安裝檔，不送帳本內容。關閉「自動檢查新版本」後，只在打開「關於」時查。',
        'Google 雲端硬碟備份（預設關）：上傳加密後的備份檔到你雲端硬碟的「${BackupWords.driveFolder}」資料夾',
        'Android 系統備份：手機開了 Google 備份時，Android 會帶走一份加密的帳本（不含照片）',
        'Google 日曆（預設關）：把卡名、定期項目名稱與扣款帳戶或入帳帳戶名寫進你選的日曆；Google 帳戶的日曆會同步到 Google。金額預設不寫。',
        '掃描電子發票：由手機上的 Google Play 服務辨識',
      ],
    ),
    (
      '讀刷卡通知（預設關）',
      [
        '只留下國泰世華的刷卡通知：金額、時間、店名、卡號末四碼；讀不懂的留原文',
        '存進加密的帳本，不連網、不送給任何人；到手機的「通知存取權」可以關掉',
      ],
    ),
    (
      '從 Gmail 帶入（預設關，只有從 GitHub 安裝的版本）',
      [
        '只向 Google 找國泰世華的消費彙整信和帳單、財政部的載具信（丟掉的也找），在手機上讀；其他信都不打開，也不寄信、刪信',
        '留下金額、時間、店名、卡號末四碼與消費類別，發票留品項與號碼，存進加密的帳本；讀不懂的留那一筆的原文，信本身不留',
        '帳單密碼要你自己輸入，加密後只存在這支手機，不進備份、不送出；按「不讀帳單」或「停止讀信」就刪掉',
        '「停止讀信」後不再讀，並撤銷 Google 的授權；雲端硬碟備份還連著時授權會留著，兩個都停用才撤銷',
      ],
    ),
    ('診斷紀錄', ['只存在手機上，已去掉名稱、備註與金額；只有你按「複製」或「下載」才會離開 App']),
    (
      '刪除資料',
      [
        '解除安裝 App 會刪掉手機上的帳本與照片',
        '手機資料夾裡的備份解除安裝後仍在：要刪除請刪掉那裡的「${BackupWords.phoneNameStart}*.etbk」',
        '不再備份到雲端硬碟時，已上傳的備份會留著：請到 Google 雲端硬碟刪除「${BackupWords.driveFolder}」資料夾',
        'Android 系統備份：在手機的 Google 備份設定裡刪除',
        '日曆：按「不再同步」會刪掉未來的事件，過去的留在日曆裡',
      ],
    ),
  ];
}
