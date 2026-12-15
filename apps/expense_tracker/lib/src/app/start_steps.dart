import 'package:flutter/material.dart';

import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:design/settings_colors.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';

import '../core/ledger/ledger.dart';
import '../core/messages/flow_messages.dart';
import '../features/overview/model/overview_settings.dart';
import 'backup_nudge.dart';
import 'platform_services.dart';

/// 總覽's notices, top to bottom: the first steps on a new book, then the
/// backup reminder ([BackupNudge.of]); null where there is neither. A book
/// not new has no steps, and nothing of them follows its saves.
Widget? overviewNotices(
  PlatformServices services,
  Ledger ledger, {
  required VoidCallback onAccounts,
  required VoidCallback onSecurity,
  required VoidCallback onBackup,
}) {
  final backup = BackupNudge.of(services, onOpen: onBackup);
  final overview = services.preferences?.overview;
  if (overview == null ||
      overview.startStepsClosed ||
      !StartSteps.isNew(ledger)) {
    return backup;
  }
  final keys = services.backupManager;
  return Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      StartSteps(
        ledger: ledger,
        overview: overview,
        onBalances: onAccounts,
        passwordSet: keys == null ? null : () => keys.hasPassword,
        passwordChanges: keys?.keysChanged,
        onPassword: onSecurity,
      ),
      ?backup,
    ],
  );
}

/// 總覽's first steps on a new book (UX-12): the accounts' balances, then
/// a password, each gone once done; the backup, the third, is the backup
/// reminder under them (`BackupNudge`). Only on a book still new (nothing
/// recorded, or its first entry under [newFor] ago), and closed for good
/// with the cross.
class StartSteps extends StatelessWidget {
  const StartSteps({
    super.key,
    required this.ledger,
    required this.overview,
    required this.onBalances,
    this.passwordSet,
    this.passwordChanges,
    this.onPassword,
  });

  final Ledger ledger;

  /// Where the steps being closed is kept.
  final OverviewSettings overview;

  /// Opens 帳戶, where the balances are set.
  final VoidCallback onBalances;

  /// Whether the book has a password; null where the app keeps none (the
  /// preview), and the step is not offered.
  final bool Function()? passwordSet;

  /// Told when the keys change, a password set among them: the step goes
  /// at once, not when 總覽 is next built (R136-5).
  final Listenable? passwordChanges;
  final VoidCallback? onPassword;

  /// How long a book counts as new.
  static const newFor = Duration(days: 30);

  /// A book with nothing recorded, or its first entry under [newFor] ago.
  static bool isNew(Ledger ledger) {
    final first = ledger.entries.firstDate;
    return first == null || ledger.today.difference(first) < newFor;
  }

  /// No account of money held has had its balance set: each still
  /// starts at 0, and none has a 對帳調整. 帳戶 sets what an account
  /// starts at while it has no records, and past them writes a 對帳調整
  /// dated today instead (D130), so either is a balance set (R140-2).
  /// Entries recorded do not set one; the step once went with the first
  /// of them (R136-5).
  static bool balancesDue(Ledger ledger) {
    final held = ledger.accounts.open.where(
      (a) => !a.kind.isDebt && a.kind != AccountKind.receivable,
    );
    bool reconciled(Account a) =>
        // Exception to as-of-today: a 對帳調整 is dated the day it is
        // written, and any one, whatever its day, is a balance set.
        ledger.entries.ofAccount(a.id).any((e) => e.isReconciliation);
    return held.every((a) => a.opening == 0 && !reconciled(a));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      overview.watch(const {OverviewTopic.startSteps}),
      ledger.watch(const {Topic.entries, Topic.accounts}),
      passwordChanges,
    ]),
    builder: (context, _) {
      if (overview.startStepsClosed || !isNew(ledger)) {
        return const SizedBox.shrink();
      }
      final password = passwordSet;
      // The cross on the first row closes them all.
      final close = IconButton(
        tooltip: FlowWords.startClose,
        icon: const GlyphIcon(Glyph.close, size: 18),
        onPressed: () => overview.update(startStepsClosed: true),
      );
      final balances = balancesDue(ledger);
      final rows = [
        if (balances)
          QuoteRow(
            key: const ValueKey('start-balances'),
            lead: const SquareIcon(
              Glyph.wallet,
              SettingsColors.backup,
              size: IconTile.row,
            ),
            title: FlowWords.startBalances,
            detail: FlowWords.startBalancesDetail,
            trailing: close,
            onTap: onBalances,
          ),
        if (password != null && !password())
          QuoteRow(
            key: const ValueKey('start-password'),
            lead: const SquareIcon(
              Glyph.key,
              SettingsColors.password,
              size: IconTile.row,
            ),
            title: FlowWords.startPassword,
            detail: FlowWords.startPasswordDetail,
            trailing: balances ? null : close,
            onTap: onPassword,
          ),
      ];
      if (rows.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: Space.s3),
        child: QuoteBoard(rows),
      );
    },
  );
}
