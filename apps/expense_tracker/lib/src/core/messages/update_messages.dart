import 'package:design/setting_topic.dart';

import 'package:design/display/amount.dart';
import 'package:design/words/words.dart';

import '../platform/update_status.dart';
import 'legal_messages.dart';

/// What 更新 says: how this build stands against the newest, and why a
/// look or a download did not work (app_update.dart, UpdateGate.kt).
abstract final class UpdateMessages {
  /// The step named in the error log when looking fails.
  static const checkStep = '檢查更新';

  /// Stops the download of an update under way.
  static const cancelDownload = '取消下載';

  /// The step named in the error log when the download fails.
  static const downloadStep = '下載更新';

  /// The step named in the error log when Android does not install it.
  static const installStep = '安裝更新';

  /// The step named in the error log when the phone cannot say whether the
  /// app may open itself, or open its page for that.
  static const openingStep = '更新後自動打開';

  /// update.json gives a size above the most an update may weigh.
  static const absurdSize = '更新檔大小不合理，已取消下載';

  /// The download went past the size update.json gave for it.
  static const grewPastSize = '下載的檔案比預期大，已中止';

  /// Android's side found an APK that is not a newer version of this app
  /// signed with the same key.
  static const notThisApp = '這個檔案不是「${Words.appName}」的新版，已刪除，不會安裝';

  /// Why a look or a download did not work, in words to act on.
  static String failure(UpdateFailure failure) => switch (failure) {
    UpdateFailure.offline => '連不上 GitHub，請稍後再試',
    UpdateFailure.refused => 'GitHub 現在沒有提供更新資訊，請稍後再試',
    UpdateFailure.unreadableFeed => '更新資訊看不懂',
    UpdateFailure.checkUnforeseen => '檢查更新失敗，請稍後再試',
    UpdateFailure.absurdSize => absurdSize,
    UpdateFailure.grewPastSize => grewPastSize,
    UpdateFailure.downloadCut => '下載中斷，請稍後再試',
    UpdateFailure.damaged => '下載的檔案不完整，請再試一次',
    UpdateFailure.notThisApp => notThisApp,
    UpdateFailure.unverified => 'Android 擋下了更新：App 還沒向 Google 登記。帳本不變，可以照常使用',
    UpdateFailure.unchecked => 'Android 查不到 App 的開發者，請連上網路再試一次',
    UpdateFailure.blocked => '手機的防護功能擋下了更新',
    UpdateFailure.noSpace => '手機空間不足，沒有更新。請清出空間再試',
    UpdateFailure.notInstalled => 'Android 沒有裝上新版，請再試一次',
    UpdateFailure.installUnforeseen => '更新時發生未預期的錯誤，請稍後再試',
  };

  /// What the panel of a newer version says: its title, the mark before
  /// each of its notes and the line for a version with none, its three
  /// choices, [install] in place of [update] once it is downloaded, and
  /// why the install did not start.
  static String newVersion(String name) => '新版 $name';
  static const noteMark = '・';
  static const noNotes = '修正與改進';
  static const update = '更新';
  static const install = '安裝';
  static const later = '晚一點再說';
  static const skip = '略過這一版';
  static const allowInstall = '請允許「${Words.appName}」安裝應用程式，回來後再按一次$install';

  /// A download under way, [share] of it done.
  static String downloading(double share) => '下載中 ${ratioWholePercent(share)}';

  /// With Android, which ends the app once the new version is in its
  /// place, and what comes [after] that.
  static String installing(AfterInstall after) => switch (after) {
    AfterInstall.opens => '安裝中，裝好會自動打開',
    AfterInstall.tells => '安裝中，裝好後點通知打開',
    AfterInstall.closes => '安裝中，裝好 App 會自動關閉',
  };

  /// This build's name in 關於: 「第 186 版（2.0.0 · 8af812b）」, the
  /// [version] and [commit] each left out when empty.
  static String build(int build, String version, String commit) =>
      '第 $build 版（${[version, commit].where((s) => s.isNotEmpty).join(' · ')}）';

  /// What 關於 says under a build Google Play updates (the play flavor):
  /// only who updates it, nothing else about updates.
  static const byGooglePlay = '由 Google Play 更新';

  /// What 關於 says under this build's [version] (empty when the build
  /// has none).
  static String status(UpdateStatus status, {required String version}) =>
      switch (status) {
        UpdateNotOffered() => byGooglePlay,
        UpdateHandBuilt() => '自行建置的版本',
        UpdateNotLooked() => '點這裡檢查更新',
        UpdateChecking() => '檢查中…',
        UpdateCurrent() => version.isEmpty ? '已是最新版本' : '已是最新版本（$version）',
        UpdateAvailable(version: final newer) => '有新版 $newer',
        UpdateDownloading(:final share) => downloading(share),
        UpdateInstalling() => '安裝中…',
        UpdateFailed(failure: final why) => failure(why),
      };
}

/// What 關於 says: its cards, the diagnostics panel and what its buttons
/// tell once done.
abstract final class AboutWords {
  /// A build made by hand or the preview's, with no version of its own.
  static const devBuild = '開發版';

  /// This build's number, in 關於's line of it.
  static String buildNumber(int build) => '第 $build 版';

  /// What 關於's card says beside the version: a newer one, or none.
  static const newer = '有新版';
  static const newest = '最新';

  static const updates = '自動檢查新版本';

  /// It looks and tells; installing is always the person's own choice.
  static const updatesDetail = '有新版會通知你，按了才更新';

  /// The app opening itself once an update is in, and what it says: where
  /// to allow it, as Android names it there, on turning it on; that it
  /// stays off, on coming back without; and the way to take it back.
  static const opening = UpdateMessages.openingStep;
  static const openingDetail = '更新裝好就回到 App';
  static const allowOpening = '請在接下來的畫面允許「${Words.appName}」顯示在其他應用程式上層';
  static const openingRefused = '沒有允許，更新後不會自動打開';
  static const openingNoPage = '這支手機沒有這項設定，更新後不會自動打開';
  static const openingTakeBack = '到系統設定收回權限';

  static const diagnostics = '診斷';

  /// The diagnostics' three figures, each a name and its figure in the report.
  static const load = '載入';
  static const frame = '影格';
  static const errors = '錯誤';
  static String reportLine(String name, String figure) => '$name：$figure';

  /// The diagnostics' two buttons, and what each says once done.
  static const copy = '複製';
  static const download = '下載';
  static const copied = '已複製診斷紀錄';
  static const downloaded = '已下載診斷紀錄';
  static const downloadFailed = '下載失敗';

  /// The preview's button that sets the made-up book back, and its note.
  static const sampleReset = '重設範例資料';
  static const sampleResetDone = '已重設範例資料';
}

/// What search finds in AboutSection: each setting's name and the other
/// words a person may type for it, marking the card that section builds.
abstract final class AboutTopics {
  static const version = SettingTopic('版本與更新', words: ['新版', '版本']);

  static const updates = SettingTopic(AboutWords.updates, words: ['更新', '版本']);

  static const opening = SettingTopic(
    AboutWords.opening,
    words: ['更新', '權限', '上層'],
  );

  static const diagnostics = SettingTopic(
    AboutWords.diagnostics,
    words: ['錯誤', '效能'],
  );

  static const sampleReset = SettingTopic(
    AboutWords.sampleReset,
    words: ['範例'],
  );

  static const licenses = SettingTopic(
    LicenseWords.title,
    words: ['授權', 'GPL', '原始碼', '開放原始碼'],
  );

  static const privacy = SettingTopic(
    PrivacyWords.title,
    words: ['隱私', '隱私權政策', '資料'],
  );
}
