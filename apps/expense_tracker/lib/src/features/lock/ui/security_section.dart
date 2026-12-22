import 'package:flutter/material.dart';
import 'package:design/setting_topic.dart';
import 'package:design/dialogs.dart';
import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:design/design_system.dart';
import 'package:design/settings_colors.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/words/words.dart';

import '../../../core/platform/ledger_keys.dart';
import '../../../core/widgets/new_recovery_code.dart';
import '../../../core/messages/key_messages.dart';
import '../../../core/messages/lock_messages.dart';
import '../model/lock_settings.dart';
import '../../../core/platform/preference_choices.dart';
import '../../../core/messages/problem_messages.dart';
import '../../../core/platform/screen_privacy.dart';
import '../../../core/diagnostics/error_log.dart';
import '../../../core/diagnostics/error_steps.dart';
import 'secret_panel.dart';

/// 安全: the password, the fingerprint, the recovery code, the backup
/// passphrase, how soon the ledger locks by itself, hiding the screens,
/// resetting the keys, and locking the ledger now.
class SecuritySection extends StatefulWidget {
  const SecuritySection({super.key, this.keys, this.privacy, this.preferences});

  final LedgerKeys? keys;
  final ScreenPrivacy? privacy;

  /// Where the auto-lock choice is kept.
  final LockSettings? preferences;

  // What search finds here (N8): each topic marks its card.
  static const topics = [
    SecurityTopics.password,
    SecurityTopics.fingerprint,
    SecurityTopics.autoLock,
    SecurityTopics.recovery,
    SecurityTopics.passphrase,
    SecurityTopics.hideScreen,
    SecurityTopics.reset,
    SecurityTopics.lockNow,
  ];

  /// The [topics] shown with these services: the fingerprint only where
  /// the phone has one, 自動上鎖 and 現在鎖上 only with a password, 隱藏畫面
  /// only where the screen can be hidden (review 39 #4).
  static List<SettingTopic> offered({
    LedgerKeys? keys,
    ScreenPrivacy? privacy,
    LockSettings? preferences,
  }) {
    final locked = keys?.hasPassword ?? false;
    return [
      if (keys != null) ...[
        SecurityTopics.password,
        if (keys.canUseFingerprint) SecurityTopics.fingerprint,
        if (preferences != null && locked) SecurityTopics.autoLock,
        SecurityTopics.recovery,
        SecurityTopics.passphrase,
      ],
      if (privacy != null) SecurityTopics.hideScreen,
      if (keys != null) SecurityTopics.reset,
      if (locked) SecurityTopics.lockNow,
    ];
  }

  @override
  State<SecuritySection> createState() => _SecuritySectionState();
}

class _SecuritySectionState extends State<SecuritySection> {
  /// Sets or changes the password. Every problem (the two new ones differ,
  /// the new one is against the rule, the current one is wrong) is said in
  /// the panel, with what was typed kept.
  Future<void> _changePassword(LedgerKeys keys) async {
    final first = !keys.hasPassword;
    final done = await showPanel<bool>(
      context,
      (_) => SecretPanel(
        glyph: Glyph.key,
        color: SettingsColors.password,
        title: first ? KeyWords.setPassword : KeyWords.changePassword,
        detail: first
            ? keys.passwordRule
            : KeyWords.changeRule(keys.passwordRule),
        askCurrent: !first,
        action: first ? KeyWords.set : KeyWords.change,
        actionKey: Keys.changePassword,
        refuse: keys.refusePassword,
        submit: (current, next) =>
            first ? keys.setPassword(next) : keys.changePassword(current, next),
      ),
    );
    if (done != true || !mounted) return;
    var said = first ? KeyWords.passwordSet : KeyWords.passwordChanged;
    if (first) {
      try {
        // A ledger started without a password has had no code to show yet.
        final code = await keys.newRecoveryCode();
        if (mounted) {
          final seen = keys.recoverySeen;
          const why = KeyWords.passwordFirstWhy;
          await showNewRecoveryCode(context, code, seen: seen, why: why);
        }
      } on Object catch (error, stack) {
        ErrorLog.instance.record(ErrorSteps.passwordChange, error, stack);
        // Said in the one note that follows, not one the next would cover.
        said = KeyWords.passwordSetNoCode;
      }
    }
    if (!mounted) return;
    setState(() {});
    showNote(context, said);
  }

  Future<void> _newRecovery(LedgerKeys keys) async {
    final ok = await confirm(
      context,
      KeyWords.recoveryConfirm,
      KeyWords.replace,
      danger: true,
      body: KeyWords.recoveryConfirmBody,
    );
    if (!ok) return;
    try {
      final code = await keys.newRecoveryCode();
      final seen = keys.recoverySeen;
      if (mounted) await showNewRecoveryCode(context, code, seen: seen);
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.passwordChange, error, stack);
      if (mounted) showNote(context, problemNote(KeyWords.notReplaced, error));
    }
  }

  /// Sets the backup passphrase, or, when one is set, sets another or
  /// stops using it.
  Future<void> _passphrase(LedgerKeys keys) async {
    final has = keys.hasBackupPassphrase;
    final done = await showPanel<bool>(
      context,
      (context) => SecretPanel(
        glyph: Glyph.safe,
        color: SettingsColors.backup,
        title: KeyWords.passphrase,
        detail: KeyWords.passphraseDetail(keys.passphraseRule),
        askCurrent: false,
        action: KeyWords.set,
        refuse: keys.refusePassphrase,
        submit: (_, next) => keys.setBackupPassphrase(next),
        extra: has
            ? PanelButton(
                KeyWords.remove,
                onTap: () => Navigator.of(context).pop(false),
              )
            : null,
      ),
    );
    if (!mounted || done == null) return;
    if (done) {
      setState(() {});
      showNote(context, KeyWords.passphraseSet);
      return;
    }
    final ok = await confirm(
      context,
      KeyWords.passphraseRemove,
      KeyWords.remove,
      danger: true,
      body: KeyWords.passphraseRemoveBody,
    );
    if (!ok) return;
    try {
      await keys.removeBackupPassphrase();
      if (!mounted) return;
      setState(() {});
      showNote(context, KeyWords.passphraseRemoved);
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.backupPassphrase, error, stack);
      if (mounted) showNote(context, refusalWords(error));
    }
  }

  /// Says what resetting the keys does and does not, asks for the current
  /// password when there is one, then resets: the app opens the ledger
  /// afresh and shows the new recovery code.
  Future<void> _resetKeys(LedgerKeys keys) async {
    final done = await showPanel<bool>(
      context,
      (_) => SecretPanel(
        glyph: Glyph.shield,
        color: SettingsColors.warning,
        title: KeyWords.reset,
        detail: KeyWords.resetWhy,
        askCurrent: keys.hasPassword,
        askNew: false,
        action: Words.reset,
        actionKey: Keys.resetGo,
        refuse: keys.refusePassword,
        submit: (current, _) =>
            // Exception to undo rule: asked by this panel, which takes the
            // current password and its own 重設 (Words.reset).
            keys.resetKeys(keys.hasPassword ? current : null),
      ),
    );
    // The ledger opened afresh on its new keys: the pages over the old
    // one go, so nothing is left working on the closed one.
    if (done == true && mounted) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  /// Turns screen hiding on or off.
  Future<void> _hideScreen(ScreenPrivacy privacy, bool on) async {
    try {
      await privacy.turn(on: on);
    } on Object catch (error, stack) {
      ErrorLog.instance.record(LockWords.hideScreenHeading, error, stack);
      if (mounted) showNote(context, LockWords.hideScreenFailed);
    }
    if (mounted) setState(() {});
  }

  /// Turns opening with the fingerprint on (the phone asks for it once)
  /// or off. Turning the phone's prompt down changes nothing and is not
  /// a fault: nothing is said and nothing noted.
  Future<void> _fingerprint(LedgerKeys keys, bool on) async {
    try {
      final done = await keys.turnFingerprint(on: on);
      if (!mounted) return;
      setState(() {});
      if (done) {
        showNote(
          context,
          on ? LockWords.fingerprintTurnedOn : LockWords.fingerprintTurnedOff,
        );
      }
    } on Object catch (e, stack) {
      ErrorLog.instance.record(LockWords.fingerprintSettingHeading, e, stack);
      if (mounted) {
        setState(() {});
        showNote(context, LockWords.fingerprintNotTurned);
      }
    }
  }

  /// How long away locks the ledger, from the one table of choices.
  void _pickAutoLock(LockSettings preferences) {
    showCenterPanel(
      context,
      glyph: Glyph.hourglass,
      color: SettingsColors.security,
      title: LockWords.autoLock,
      detail: LockWords.autoLockWhy,
      body: (context) => ListenableBuilder(
        listenable: preferences.watch(const {LockTopic.lock}),
        builder: (context, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final choice in AutoLock.values)
              _Choice(
                key: Keys.autoLockChoice(choice.name),
                label: choice.label,
                chosen: choice == preferences.autoLock,
                onTap: () => preferences.update(autoLock: choice),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final keys = widget.keys;
    final privacy = widget.privacy;
    final preferences = widget.preferences;
    return CardGrid(
      [
        if (keys != null) ...[
          SettingCard(
            topic: SecurityTopics.password,
            key: Keys.password,
            glyph: Glyph.key,
            color: keys.passwordBelowRule
                ? SettingsColors.warning
                : SettingsColors.password,
            title: KeyWords.password,
            detail: !keys.hasPassword
                ? KeyWords.passwordNotSet
                : keys.passwordBelowRule
                ? KeyWords.passwordBelowRule
                : KeyWords.passwordSetTap,
            onTap: () => _changePassword(keys),
          ),
          // Only where the phone can confirm one and there is a password
          // for it to stand in for.
          if (keys.canUseFingerprint)
            SettingCard(
              topic: SecurityTopics.fingerprint,
              key: Keys.fingerprintSwitch,
              glyph: Glyph.shield,
              color: SettingsColors.security,
              title: LockWords.fingerprint,
              detail: keys.fingerprintOn
                  ? LockWords.fingerprintOn
                  : LockWords.fingerprintOff,
              value: keys.fingerprintOn,
              onChanged: (on) => _fingerprint(keys, on),
              onTap: () => _fingerprint(keys, !keys.fingerprintOn),
            ),
          // A ledger without a password never locks.
          if (preferences != null && keys.hasPassword)
            ListenableBuilder(
              listenable: preferences.watch(const {LockTopic.lock}),
              builder: (context, _) => SettingCard(
                topic: SecurityTopics.autoLock,
                key: Keys.autoLock,
                glyph: Glyph.hourglass,
                color: SettingsColors.security,
                title: LockWords.autoLock,
                detail: LockWords.autoLockDetail(preferences.autoLock),
                onTap: () => _pickAutoLock(preferences),
              ),
            ),
          SettingCard(
            topic: SecurityTopics.recovery,
            glyph: Glyph.lifebuoy,
            color: SettingsColors.recovery,
            title: KeyWords.recoveryCode,
            detail: KeyWords.recoveryAbout,
            onTap: () => _newRecovery(keys),
          ),
          SettingCard(
            topic: SecurityTopics.passphrase,
            key: Keys.passphrase,
            glyph: Glyph.safe,
            color: SettingsColors.backup,
            title: KeyWords.passphrase,
            detail: keys.hasBackupPassphrase
                ? KeyWords.passphraseOn
                : KeyWords.passphraseOff,
            onTap: () => _passphrase(keys),
          ),
        ],
        if (privacy != null)
          SettingCard(
            topic: SecurityTopics.hideScreen,
            key: Keys.hideScreen,
            glyph: Glyph.eyeOff,
            color: SettingsColors.appearance,
            // The recent apps list never shows the ledger, and the lock
            // screen is never in a screenshot, switched on or not: this
            // stops screenshots and recordings of the open ledger too.
            title: LockWords.hideScreen,
            detail: privacy.on
                ? LockWords.hideScreenOn
                : LockWords.hideScreenOff,
            value: privacy.on,
            onChanged: (on) => _hideScreen(privacy, on),
            onTap: () => _hideScreen(privacy, !privacy.on),
          ),
        if (keys != null)
          SettingCard(
            topic: SecurityTopics.reset,
            key: Keys.resetKeys,
            glyph: Glyph.shield,
            color: SettingsColors.warning,
            title: KeyWords.reset,
            detail: KeyWords.resetDetail,
            onTap: () => _resetKeys(keys),
          ),
        if (keys != null && keys.hasPassword)
          SettingCard(
            topic: SecurityTopics.lockNow,
            key: Keys.lockNow,
            glyph: Glyph.lock,
            color: SettingsColors.about,
            title: KeyWords.lockNow,
            detail: KeyWords.lockNowAbout,
            onTap: keys.lock,
          ),
      ],
      columns: 1,
      gap: 10,
    );
  }
}

/// One of the auto-lock choices: its words, ticked when it is in force.
class _Choice extends StatelessWidget {
  const _Choice({
    super.key,
    required this.label,
    required this.chosen,
    required this.onTap,
  });

  final String label;
  final bool chosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: chosen,
    inMutuallyExclusiveGroup: true,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(Radii.large),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: Space.target),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.s4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontWeight: chosen ? FontWeight.w700 : FontWeight.w500,
                    color: chosen
                        ? deepOf(SettingsColors.security)
                        : AppColors.ink,
                  ),
                ),
              ),
              if (chosen)
                const GlyphIcon(Glyph.check, color: SettingsColors.security),
            ],
          ),
        ),
      ),
    ),
  );
}
