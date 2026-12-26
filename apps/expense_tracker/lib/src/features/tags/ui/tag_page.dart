import 'package:domain/data_exchange.dart' show shopName;
import 'package:flutter/material.dart';

import 'package:design/sizes.dart';
import 'package:design/display/amount.dart';
import 'package:design/display/shown.dart';
import 'package:design/glyphs.dart';

import '../../../core/widgets/entry_tile.dart';
import '../../../core/widgets/icons.dart';

import 'package:design/theme.dart';
import 'package:design/design_system.dart';

import '../../../core/ledger/ledger.dart';
import '../../../core/ledger/services/name_uses.dart';
import '../../../core/widgets/ask_uses.dart';
import '../../../core/messages/visit_messages.dart';

import 'package:design/words/done_messages.dart';

import '../../../core/navigation/nav.dart';
import '../model/tag_summary.dart';

import 'package:design/display/date.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/words/words.dart';

import 'merchant_bars.dart' show merchantColor;
import 'tag_summary_blocks.dart';

/// How many entries a tag's or a merchant's page lists, newest first:
/// past it, the page says where the rest are.
const tagRowLimit = 200;

/// A tag's page or a merchant's: the big card with ⋯ (改名, 合併到…,
/// 刪除), then its entries on a white board, each opening that entry.
class TagPage extends StatelessWidget {
  const TagPage({
    super.key,
    required this.ledger,
    required this.nav,
    required this.name,
    this.merchant = false,
  });

  final Ledger ledger;
  final Nav nav;
  final String name;
  final bool merchant;

  String get _shown => merchant ? shopName(name) : '#$name';

  /// Renames, merges ([to] another's name) or, with an empty [to],
  /// deletes the tag or merchant, told with 復原 (D82).
  void _move(BuildContext context, String to, {bool merge = false}) {
    final undo = merchant
        ? ledger.entryCommands.renameMerchant(name, to)
        : ledger.entryCommands.renameTag(name, to);
    final into = merchant ? to : '#$to';
    showUndo(
      context,
      to.isEmpty
          ? DoneWords.deleted(_shown)
          : merge
          ? DoneWords.merged(_shown, into)
          : DoneWords.renamed(_shown, into),
      undo,
    );
  }

  /// What a merge or a delete of it changes, asked with first (A56, G27).
  NameUses get _uses => usesOf(
    // Exception to as-of-today: a new name reaches every entry written.
    ledger.entries.all,
    ledger.recurring.all,
    merchant: merchant ? name : null,
    tag: merchant ? null : name,
  );

  Future<bool> _askMerge(BuildContext context, String into) => askMerge(
    context,
    _uses,
    from: _shown,
    into: merchant ? shopName(into) : '#$into',
  );

  /// The others to merge into: every tag, those only on 預定 entries too
  /// (review 88, R88-5); every merchant written, whatever it is on, so a
  /// rename into one is told as the merge it is (review 100, R100-5).
  List<String> _others() => [
    for (final other
        in merchant
            ? ledger.nameService.merchantNames
            : ledger.nameService.tags)
      if (other != name) other,
  ];

  void _openOther(String other) =>
      nav.open(merchant ? AppRoutes.merchant(other) : AppRoutes.tag(other));

  Future<void> _rename(BuildContext context) async {
    final typed = await showSheet<String>(
      context,
      (_) => _RenameSheet(name: name, merchant: merchant),
    );
    if (typed == null || typed == name || !context.mounted) return;
    // A name another has merges into it.
    final merge = _others().contains(typed);
    if (merge && !await _askMerge(context, typed)) return;
    if (!context.mounted) return;
    _move(context, typed, merge: merge);
    _openOther(typed);
  }

  Future<void> _merge(BuildContext context) async {
    final into = await showSheet<String>(
      context,
      (context) => Padding(
        padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s5),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Center(
              child: Text(
                '合併到',
                style: TextStyle(
                  fontSize: TextSize.heading,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(height: Space.s4),
            Flexible(
              child: SingleChildScrollView(
                child: CardGrid(columns: 3, gap: 10, [
                  for (final other in _others())
                    ColorCard(
                      color: nameColor(other),
                      radius: Radii.large,
                      label: merchant ? shopName(other) : '#$other',
                      onTap: () => Navigator.of(context).pop(other),
                      padding: const EdgeInsets.symmetric(
                        vertical: Space.s4,
                        horizontal: Space.s2,
                      ),
                      child: WholeText(
                        merchant ? shopName(other) : '#$other',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: TextSize.body,
                          fontWeight: FontWeight.w800,
                          color: deepOf(nameColor(other)),
                        ),
                      ),
                    ),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
    if (into == null || !context.mounted) return;
    if (!await _askMerge(context, into) || !context.mounted) return;
    _move(context, into, merge: true);
    _openOther(into);
  }

  /// Takes the tag or merchant off its entries, which stay.
  Future<void> _remove(BuildContext context) async {
    if (!await askNameDeleted(context, _uses, _shown)) return;
    if (!context.mounted) return;
    _move(context, '');
    nav.back();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      // The entries of the tag or merchant, their categories' icons.
      listenable: ledger.watch(const {Topic.entries, Topic.categories}),
      builder: (context, _) {
        // Each is kept per change of the entries (review 86, R86-3).
        final project = merchant
            ? null
            : tagSummaryOf(ledger.nameService, name, ledger.today);
        final entries = merchant
            ? ledger.nameService.visitsTo(name)
            : project?.entries ?? const <Entry>[];
        final menu = DotsMenu([
          DotsItem(Glyph.edit, '改名', () => _rename(context)),
          if (_others().isNotEmpty)
            DotsItem(Glyph.merge, '合併到…', () => _merge(context)),
          DotsItem(
            Glyph.trash,
            merchant ? '刪除商家' : '刪除標籤',
            () => _remove(context),
            danger: true,
          ),
        ]);
        return HeadedList(
          padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s8),
          header: CenterHeader(_shown, onBack: nav.back),
          children: [
            if (entries.isEmpty)
              EmptyState(
                glyph: merchant ? Glyph.store : Glyph.ticket,
                color: merchant ? merchantColor : tagColor,
                message: '沒有紀錄',
              )
            else ...[
              if (merchant)
                _VisitsCard(
                  name: name,
                  visits: entries,
                  today: ledger.today,
                  menu: menu,
                )
              else
                TagSummaryCard(
                  project: project!,
                  shown: Shown(ledger.amounts.hidden),
                  today: ledger.today,
                  colorOf: (name) =>
                      shownColor(Color(ledger.category(name).color)),
                  menu: menu,
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  Space.s2,
                  Space.s5,
                  Space.s2,
                  Space.s2,
                ),
                child: Text(
                  merchant
                      ? Words.records
                      : '${Words.records} · ${countOf(entries.length, CountUnit.entries)}',
                  style: const TextStyle(
                    fontSize: TextSize.body,
                    fontWeight: FontWeight.w800,
                    color: AppColors.muted,
                  ),
                ),
              ),
              QuoteBoard([
                for (final e in entries.take(tagRowLimit))
                  QuoteRow(
                    lead: SquareIcon(
                      iconFor(ledger.category(e.category).icon),
                      shownColor(Color(ledger.category(e.category).color)),
                      size: IconTile.row,
                    ),
                    title: e.title,
                    detail: formatDay(e.date, today: ledger.today),
                    spokenDetail:
                        '${e.category}，'
                        '${formatDay(e.date, today: ledger.today)}',
                    trailing: EntryFigure(ledger, e),
                    figureUnder: true,
                    onTap: () => nav.showEntry(e),
                  ),
              ]),
              if (entries.length > tagRowLimit)
                Padding(
                  padding: const EdgeInsets.all(Space.s3),
                  child: Text(
                    onlyLatestWords(tagRowLimit, name),
                    style: mutedSmall,
                  ),
                ),
            ],
          ],
        );
      },
    );
  }
}

/// A merchant's card: 去過 N 次, when last and first, of the spending
/// that counts [today], as the 商家 list counts it (review 97, R97-3); a
/// 預定 visit and income at the shop are listed below, not counted. With
/// none yet: 還沒去過, and the next 預定 day when there is one.
class _VisitsCard extends StatelessWidget {
  const _VisitsCard({
    required this.name,
    required this.visits,
    required this.today,
    required this.menu,
  });

  final String name;
  final List<Entry> visits;
  final DateTime today;
  final Widget menu;

  @override
  Widget build(BuildContext context) {
    final color = nameColor(name);
    final ink = deepOf(color);
    final been = [
      for (final e in visits)
        if (e.type == EntryType.expense && countsOn(e.date, today)) e,
    ];
    // Only spending ahead is a visit to come: a 預定 income is none
    // (review 100, R100-6).
    final ahead = [
      for (final e in visits)
        if (e.type == EntryType.expense && !countsOn(e.date, today)) e,
    ];
    return Container(
      padding: const EdgeInsets.fromLTRB(
        Space.s4,
        Space.s3,
        Space.s3,
        Space.s3,
      ),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Radii.largeIncreased),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [tintOf(color, 0.4), tintOf(color, 0.2)],
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '去過 ',
                        style: TextStyle(
                          fontSize: TextSize.body,
                          fontWeight: FontWeight.w700,
                          color: ink,
                        ),
                      ),
                      TextSpan(
                        text: '${been.length}',
                        style: const TextStyle(
                          fontSize: TextSize.big,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const TextSpan(
                        text: ' 次',
                        style: TextStyle(
                          fontSize: TextSize.title,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  visitsLine(
                    today: today,
                    latest: been.firstOrNull?.date,
                    first: been.lastOrNull?.date,
                    next: ahead.lastOrNull?.date,
                  ),
                  style: TextStyle(
                    fontSize: TextSize.body,
                    fontWeight: FontWeight.w700,
                    color: ink,
                  ),
                ),
              ],
            ),
          ),
          menu,
        ],
      ),
    );
  }
}

/// 改名: the name in a field on the tag's tint, `#` before a tag's;
/// 完成 on the keyboard saves it.
class _RenameSheet extends StatefulWidget {
  const _RenameSheet({required this.name, required this.merchant});

  final String name;
  final bool merchant;

  @override
  State<_RenameSheet> createState() => _RenameSheetState();
}

class _RenameSheetState extends State<_RenameSheet> {
  late final _text = TextEditingController(text: widget.name);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _done() {
    // A tag's # is how it is shown, not its name; a merchant's is its own
    // (「#1 咖啡」, review 97, R97-6).
    final trimmed = _text.text.trim();
    final typed = widget.merchant
        ? trimmed
        : trimmed.replaceFirst(RegExp('^#'), '');
    EditGuard.close(context, typed.isEmpty ? null : typed);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _text,
    builder: (context, form) =>
        EditGuard(changed: _text.text != widget.name, child: form!),
    child: _form(),
  );

  Widget _form() {
    final color = nameColor(widget.name);
    final ink = deepOf(color);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        Space.s5,
        0,
        Space.s5,
        // showSheet already lifts the sheet over the keyboard.
        Space.s5,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Center(
            child: Text(
              '改名',
              style: TextStyle(
                fontSize: TextSize.heading,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: Space.s4),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: Space.s4,
              // The field's own padding makes up the rest, so it is a
              // 48 dp target and the block is as tall as before.
              vertical: Space.s2,
            ),
            decoration: BoxDecoration(
              color: tintOf(color, 0.25),
              borderRadius: BorderRadius.circular(Radii.largeIncreased),
            ),
            child: Row(
              children: [
                if (!widget.merchant)
                  Text(
                    '# ',
                    style: TextStyle(
                      fontSize: TextSize.large,
                      fontWeight: FontWeight.w800,
                      color: color,
                    ),
                  ),
                Expanded(
                  child: TextField(
                    controller: _text,
                    autofocus: true,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _done(),
                    style: TextStyle(
                      fontSize: TextSize.large,
                      fontWeight: FontWeight.w800,
                      color: ink,
                    ),
                    // With this much over and under the words, 48 dp to tap.
                    decoration: const InputDecoration.collapsed(hintText: '')
                        .copyWith(
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: Space.s3,
                          ),
                        ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: Space.s4),
          Row(
            children: [
              const Expanded(child: CancelButton()),
              const SizedBox(width: Space.s2),
              Expanded(
                flex: 2,
                child: PanelButton(
                  Words.done,
                  color: AppColors.accent,
                  onTap: _done,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
