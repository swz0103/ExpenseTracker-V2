import 'package:flutter/material.dart';

import 'package:design/code_field.dart';
import 'package:design/design_system.dart';

import 'lock_parts.dart';

import 'package:design/words/words.dart';

import '../../../../core/messages/key_messages.dart';
import '../../../../core/messages/lock_messages.dart' show LockWords;

/// Opening a ledger with the recovery code given when it was made, when
/// the password is forgotten. The code is shown as typed, in its groups:
/// it is read off paper ([CodeField]).
class RecoveryView extends StatelessWidget {
  const RecoveryView({
    super.key,
    required this.code,
    required this.busy,
    required this.onSubmit,
    required this.onPassword,
    this.onBack,
    this.problem,
    this.waiting,
    this.passphrase = false,
  });

  final TextEditingController code;
  final bool busy;
  final VoidCallback onSubmit;

  /// Back to the password: 改用密碼.
  final VoidCallback onPassword;

  /// Back to the first screen; none when there is nothing to go back to.
  final VoidCallback? onBack;
  final String? problem;

  /// Said in place of [problem] while the code may not be typed: the wait
  /// after too many wrong ones, counting down.
  final String? waiting;

  /// Whether a backup password opens it as well.
  final bool passphrase;

  @override
  Widget build(BuildContext context) {
    final back = onBack;
    return LockForm(
      title: passphrase
          ? KeyWords.typeRecoveryOrPassphrase
          : KeyWords.typeRecovery,
      fields: [
        CodeField(
          controller: code,
          label: passphrase
              ? KeyWords.recoveryOrPassphrase
              : KeyWords.recoveryCode,
          password: passphrase,
          enabled: waiting == null,
          onSubmitted: onSubmit,
        ),
      ],
      action: '打開',
      busy: busy,
      onSubmit: onSubmit,
      problem: problem,
      waiting: waiting,
      extras: [
        LockLink(LockWords.usePassword, onPassword, busy: busy),
        if (back != null)
          LockLink(Words.back, back, busy: busy, key: Keys.back),
      ],
    );
  }
}
