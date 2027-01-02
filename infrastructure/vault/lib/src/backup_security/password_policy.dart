import 'package:unorm_dart/unorm_dart.dart' as unorm;

import 'common_passwords.dart';
import 'recovery_code.dart';

/// Decimal digits of any script, such as ０-９ typed full width.
final _digits = RegExp(r'^\p{Nd}+$', unicode: true);

/// Why a password is refused by a [PasswordPolicy].
enum PasswordProblem {
  /// Fewer characters than [PasswordPolicy.minimumLength].
  tooShort,

  /// Only digits, such as a PIN: a small space to guess from.
  allDigits,

  /// One of those guessed first ([isCommonPassword]), such as `qwer1234`.
  common,

  /// A recovery code, as a backup passphrase ([looksLikeRecoveryCode]):
  /// where either is typed it would be taken for the code.
  recoveryCode,
}

/// What a password must be to be set: [standard] for the app password and
/// [passphrase] for the backup passphrase, wherever one is set. A password
/// set before a rule changed keeps working for unlocking; only setting one
/// checks.
///
/// Length counts Unicode code points after NFC normalization, the form a
/// password is stretched in.
final class PasswordPolicy {
  const PasswordPolicy({
    this.minimumLength = 8,
    this.lengthAlone = false,
    this.beside = false,
  });

  /// The rule every password the person sets is held to.
  ///
  /// 8 characters at least, not digits alone and not one of those guessed
  /// first: it keeps out the easiest to guess.
  static const standard = PasswordPolicy();

  /// The rule a backup passphrase is held to: 12 characters at least, and
  /// the rest as [standard]. Stricter than [standard] because the passphrase
  /// opens every backup, which anyone holding the file can try offline
  /// with no wait between guesses.
  static const passphrase = PasswordPolicy(minimumLength: 12, beside: true);

  /// The fewest code points a password may have.
  final int minimumLength;

  /// Whether length is all that counts, as in the first versions, whose
  /// passwords the tools and tests still make.
  final bool lengthAlone;

  /// Whether it is typed where the recovery code may be too, and so must
  /// not read as one.
  final bool beside;

  /// The NFC form of [password], as it is stretched.
  static String normalize(String password) => unorm.nfc(password);

  /// The first rule [password] breaks, or null when it may be set.
  PasswordProblem? check(String password) {
    final normalized = normalize(password);
    if (normalized.runes.length < minimumLength) {
      return PasswordProblem.tooShort;
    }
    if (lengthAlone) return null;
    if (beside && looksLikeRecoveryCode(normalized)) {
      return PasswordProblem.recoveryCode;
    }
    if (_digits.hasMatch(normalized)) return PasswordProblem.allDigits;
    if (isCommonPassword(normalized)) return PasswordProblem.common;
    return null;
  }

  /// Whether a password already in use would no longer be accepted if set
  /// today, so the person can be asked to change it.
  bool isBelow(String password) => check(password) != null;
}
