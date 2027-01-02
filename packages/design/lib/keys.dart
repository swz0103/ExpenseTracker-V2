import 'package:flutter/foundation.dart';

/// The keys tests find the app's controls by, so a test keeps working
/// when the words on a button change. Tests look for words only to check
/// the words themselves (docs/conventions.md).
abstract final class Keys {
  /// A tab of the bar at the foot, by its name: 總覽, 紀錄, 帳戶, 更多.
  static Key tab(String name) => ValueKey('tab:$name');

  /// A tool's tile in 更多 or a card on 設定, by its name.
  static Key tool(String name) => ValueKey('tool:$name');

  /// A button a row slides open, such as 編輯 or 刪除.
  static Key swipe(String name) => ValueKey('swipe:$name');

  /// The button of a note at the foot of the screen, such as 復原.
  static Key snack(String name) => ValueKey('snack:$name');

  /// A choice of a small menu, such as a record's long-press menu.
  static Key menu(String name) => ValueKey('menu:$name');

  /// A key of the amount calculator: a digit, an operation or 完成.
  static Key calc(String name) => ValueKey('calc:$name');

  /// A key of 記一筆's keypad under the form, by what it types.
  static Key pad(String name) => ValueKey('pad:$name');

  /// Why the calculator's sum cannot be kept, under its figure.
  static const calcProblem = ValueKey('calc-problem');

  /// A widget 外觀與操作 › 桌面小工具 puts on the home screen, by its name.
  static Key placeWidget(String name) => ValueKey('place-widget:$name');

  /// A record listed on 待檢查紀錄, by its id.
  static Key review(String id) => ValueKey('review:$id');

  /// 看過了 on the record [id] of 待檢查紀錄.
  static Key reviewSeen(String id) => ValueKey('review-seen:$id');

  /// 看過了 on 待檢查紀錄's records put right by themselves.
  static const reviewSeenAll = ValueKey('review-seen:auto-fixed');

  /// The composer's main button: 記下支出, 記下代墊 and the like.
  static const save = ValueKey('compose:save');

  /// The composer's 刪除 (an entry looked at) or 暫存 (a new one).
  static const discard = ValueKey('compose:discard');

  /// 復原 in the form of 記一筆 after 全部清掉.
  static const putBackCleared = ValueKey('compose:put-back');

  /// 儲存 of a category being added or changed.
  static const saveCategory = ValueKey('category:save');

  /// 略過 beside 入帳 on 定期交易: the item [id]'s [day].
  static Key recurringSkip(String id, DateTime day) =>
      ValueKey(('recurring-skip', id, day));

  /// The dot under [day] in the day picker: the day has entries.
  static Key dayMark(DateTime day) => ValueKey(('day-mark', day));

  /// 全部略過 on the question about recurring days waiting.
  static const heldSkipAll = ValueKey('held:skip-all');

  /// The import preview's caption that reads the file's 支出 the other
  /// way, signed or plain.
  static const importFlipSigns = ValueKey('import:flip-signs');

  /// The yes of a question asked before something is done, such as 刪除.
  static const confirm = ValueKey('dialog:confirm');

  /// [confirm]'s other choice, 取消 or what it was named.
  static const confirmCancel = ValueKey('dialog:cancel');

  /// The line typed into askText's panel.
  static const askedText = ValueKey('dialog:text');

  /// An edit form's 取消 (EditGuard).
  static const cancelEdit = ValueKey('form:cancel');

  /// A way out of a book that could not be opened: retry, restore or
  /// export.
  static Key loadFailed(String what) => ValueKey('load-failed:$what');

  /// 匯出診斷 under a failure line of the lock or welcome views.
  static const exportDiagnostics = ValueKey('diagnostics:export');

  /// A way out of a book held back from its upgrade because the copy
  /// before it could not be kept: retry, export, or go on without it.
  static Key upgradeHeld(String what) => ValueKey('upgrade-held:$what');

  /// A way on from the notice of rows set aside: export, restore or
  /// continue.
  static Key quarantine(String what) => ValueKey('quarantine:$what');

  /// 刪除 on the bar over entries picked by a long press.
  static const deletePicked = ValueKey('ledger:delete-picked');

  /// The receipt square on the composer, while it has no photo.
  static const receipt = ValueKey('compose:receipt');

  /// Where a receipt's photo comes from: the camera, or the album.
  static Key receiptSource({required bool camera}) =>
      ValueKey('receipt:${camera ? 'camera' : 'album'}');

  /// The composer's fold of merchant, tags, note and receipt.
  static const extras = ValueKey('compose:extras');

  /// 完成 at the top of a whole-screen task, such as 排序帳戶.
  static const done = ValueKey('flow:done');

  /// 關於's card with the version: tapped, it looks for a newer one.
  static const checkUpdate = ValueKey('update:check');

  /// 設定's magnifier, and the ✕ it turns to.
  static const searchSettings = ValueKey('settings:search');

  /// The switch that keeps backups with photos to Wi-Fi.
  static const photosOnWifi = ValueKey('backup:photos-on-wifi');

  /// 重新選擇 on the folder card, when the folder no longer lets the app
  /// write.
  static const chooseFolderAgain = ValueKey('backup:choose-folder-again');

  /// 雲端硬碟's 現在備份.
  static const backUpNow = ValueKey('backup:now');

  /// The update panel's 更新 (安裝 once downloaded), 晚一點再說 and
  /// 略過這一版.
  static const install = ValueKey('update:install');
  static const later = ValueKey('update:later');
  static const skip = ValueKey('update:skip');

  /// The lock screen's choices on the welcome page and back from them.
  static const newBook = ValueKey('lock:new');
  static const restore = ValueKey('lock:restore');
  static const restoreFound = ValueKey('lock:restore-found');
  static const back = ValueKey('lock:back');

  /// The unlock screen's 忘記密碼？.
  static const forgot = ValueKey('lock:forgot');

  /// The unlock screen's 輸入帳本密碼, which brings the keyboard back.
  static const typePassword = ValueKey('lock:type-password');

  /// 安全: the password card, its 變更, and 現在鎖上.
  static const password = ValueKey('security:password');
  static const changePassword = ValueKey('security:change');
  static const lockNow = ValueKey('security:lock-now');

  /// 安全: the backup passphrase card, and 重設金鑰 with its button.
  static const passphrase = ValueKey('security:passphrase');
  static const resetKeys = ValueKey('security:reset-keys');
  static const resetGo = ValueKey('security:reset-go');

  /// The restore form's 還原.
  static const restoreGo = ValueKey('lock:restore-go');

  /// What is drawn over the whole app while the ledger may not be seen.
  static const lockCover = ValueKey('lock:cover');

  /// The lock screen's wait after wrong passwords, counting down.
  static const unlockWait = ValueKey('lock:wait');

  /// The lock screen's fingerprint button.
  static const fingerprint = ValueKey('lock:fingerprint');

  /// 安全: the fingerprint switch, 自動上鎖 and each of its choices, and
  /// 禁止截圖.
  static const fingerprintSwitch = ValueKey('security:fingerprint');
  static const autoLock = ValueKey('security:auto-lock');
  static Key autoLockChoice(String name) =>
      ValueKey('security:auto-lock:$name');
  static const hideScreen = ValueKey('security:hide-screen');

  /// The [index]th of the items chooseOne (dialogs.dart) offers, from 0.
  static Key choice(int index) => ValueKey('choice:$index');

  /// The screen asking for a new password after the recovery code: its
  /// button, and the way to choose no password.
  static const newPassword = ValueKey('keys:new-password');
  static const noPassword = ValueKey('keys:no-password');

  /// A card page's 下次結帳, which moves the next close.
  static const moveClose = ValueKey('card:move-close');

  /// 目前餘額, or 目前欠款, on the account form.
  static const accountBalance = ValueKey('account:balance');

  /// 期初餘額 on the form of an account with records.
  static const accountOpening = ValueKey('account:opening');

  /// 本期應繳 on the form of a card that owes something.
  static const accountBill = ValueKey('account:bill');

  /// 信用額度 on a card's form.
  static const accountLimit = ValueKey('account:limit');

  /// The account form's own broker discount.
  static const accountDiscount = ValueKey('account:broker-discount');

  /// The account form's 證券交割戶？, which shows the broker discount.
  static const accountBroker = ValueKey('account:broker');

  /// 卡號末四碼 on a card's form.
  static const accountLastFour = ValueKey('account:last-four');

  /// The button of a page with nothing on it (EmptyState), by page.
  static Key emptyAction(String page) => ValueKey('empty:$page');

  /// A report's line under the category blocks for a category its refunds
  /// took below nothing, by category; it opens that category's entries.
  static Key reportRefunded(String name) => ValueKey('report-refunded:$name');

  /// The tour's 略過.
  static const skipTour = ValueKey('tour:skip');

  /// The tour's card at the stop it is on, 略過 among its buttons.
  static const tourCard = ValueKey('tour:card');

  /// 取消下載 of an update under way.
  static const cancelDownload = ValueKey('update:cancel-download');

  /// 到系統設定收回權限 under 更新後自動打開.
  static const openingTakeBack = ValueKey('update:opening-take-back');
}
