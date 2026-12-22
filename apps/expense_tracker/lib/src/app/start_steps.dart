import 'package:flutter/material.dart';

import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:design/settings_colors.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';

import '../core/ledger/ledger.dart';
import '../core/messages/flow_messages.dart';
import '../core/navigation/nav.dart';
import '../features/overview/model/overview_settings.dart';
import '../features/overview/model/start_items.dart';
import '../features/overview/ui/sections/start_section.dart';
import 'backup_nudge.dart';
import 'platform_services.dart';

/// 總覽's notices, top to bottom: the first steps on a new book, then the
/// backup reminder ([BackupNudge.of]); null where there is neither. A book
/// not new has no steps, and nothing of them follows its saves.
Widget? overviewNotices(
  PlatformServices services,
  Ledger ledger, {
  required Nav nav,
  required VoidCallback onAccounts,
}) {
  final backup = BackupNudge.of(services, onOpen: () => _toBackup(nav));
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
        onPassword: () =>
            nav.open(AppRoutes.settingsPart(SettingsDestination.security)),
      ),
      ?backup,
    ],
  );
}

/// Opens 備份與還原.
void _toBackup(Nav nav) =>
    nav.open(AppRoutes.settingsPart(SettingsDestination.backup));

/// 開始使用 at the foot of 首頁 ([StartSection]), of [services]; null where
/// the app keeps no choices, on a book not new, and once closed, so nothing
/// of it follows the saves of a book in use.
Widget? overviewStart(
  PlatformServices services,
  Ledger ledger, {
  required Nav nav,
  required VoidCallback onAccounts,
}) {
  final preferences = services.preferences;
  if (preferences == null ||
      preferences.overview.startCardClosed ||
      !StartSteps.isNew(ledger)) {
    return null;
  }
  final backup = preferences.backup;
  final drive = services.drive;
  final phone = services.phone;
  return StartSection(
    changes: Listenable.merge([
      ledger.watch(const {Topic.entries, Topic.accounts, Topic.budgets}),
      BackupNudge.changesOf(backup: backup, drive: drive, phone: phone),
    ]),
    settings: preferences.overview,
    entries: ledger.entries,
    accounts: ledger.accounts,
    budgets: ledger.budgets,
    today: () => ledger.today,
    backupOn: () => BackupNudge.backupOn(
      drive: drive,
      phone: phone,
      unread: backup.privateUnread,
    ),
    onStart: (item) => switch (item) {
      StartItem.entry => nav.compose().ignore(),
      StartItem.accounts => onAccounts(),
      StartItem.backup => _toBackup(nav),
      StartItem.budget => nav.open(AppRoutes.budgets),
    },
  );
}

/// 總覽's first steps on a new book (UX-12): the accounts' balances, then
/// a password, each gone once done; the backup, the third, is the backup
/// reminder under them (`BackupNudge`). Only on a book still new (nothing
/// recorded, or its first entry under [newBookFor] ago), and closed for good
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

  /// A book with nothing recorded, or its first entry not long ago
  /// ([isNewBook], as 開始使用 has it).
  static bool isNew(Ledger ledger) => isNewBook(ledger.entries, ledger.today);

  /// No account of money held has had its balance set ([balanceSet]). The
  /// step once went with the first entry (R136-5).
  static bool balancesDue(Ledger ledger) =>
      !balanceSet(ledger.accounts, ledger.entries);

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
