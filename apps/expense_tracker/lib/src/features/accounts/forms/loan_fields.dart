import 'package:core/money/amount_parser.dart' show parseAmount;
import 'package:flutter/material.dart';

import 'package:design/display/date.dart';
import 'package:design/display/amount.dart';
import 'package:design/glyphs.dart';
import 'package:design/number_pad.dart';

import 'package:design/theme.dart';
import 'package:design/design_system.dart';

import 'package:ledger_loans/ledger_loans.dart' show repayName;

import '../../../core/ledger/ledger.dart';
import '../../../core/widgets/calculator.dart';
import '../../../core/messages/validation_messages.dart';
import '../../../core/widgets/pickers.dart';

import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/words/words.dart';

import '../model/account_form_periods.dart';
import 'loan_cards.dart';
import 'loan_blocks.dart';
import 'account_editor_state.dart';
import 'account_editor_edit_card.dart';

// The loan's form as cards: the loan itself on top, typed onto, with its
// rate, months and day as blocks; what it costs a month and in all; how
// it is paid back; and the accounts it is paid from and went into.

extension LoanFields on AccountEditorState {
  List<Widget> loanFields(Account? old) {
    final color = nameColor(
      accountForm.name.trim().isEmpty ? '貸款' : accountForm.name.trim(),
    );
    return [
      Text(
        old == null ? '新增貸款' : '編輯貸款',
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: TextSize.heading,
          fontWeight: FontWeight.w700,
        ),
      ),
      const SizedBox(height: Space.s3),
      _loanCard(old, color),
      for (final problem in [
        accountForm.startProblem,
        accountForm.periodsProblem,
      ])
        if (problem != null)
          Padding(
            padding: const EdgeInsets.only(top: Space.s1),
            child: Text(problem, style: dangerText),
          ),
      const SizedBox(height: Space.s2),
      LoanEstimate(
        ledger: widget.ledger,
        plan: accountForm.plan,
        repay: accountForm.repay,
        color: color,
      ),
      const SizedBox(height: Space.s2),
      _repayChoice(color),
      const SizedBox(height: Space.s2),
      _loanAccounts(old),
      countedRow,
      buttons(old),
    ];
  }

  /// The loan itself, typed onto: its principal, what is owed, its rate,
  /// months and day, each opening its own picker.
  Widget _loanCard(Account? old, Color color) {
    String money(int? v) => v == null ? '0' : groupDigits(v);
    final principal = accountForm.typedPrincipal;
    final owed = accountForm.typedOwed;
    return LoanCard(
      color: color,
      name: nameField,
      principal: money(principal),
      owed: owed == null ? (old == null ? '同本金' : '0') : groupDigits(owed),
      rate: accountForm.rate.trim().isEmpty
          ? '—'
          : '${accountForm.rate.trim()}%',
      months: accountForm.typedMonths == null
          ? '—'
          : countOf(accountForm.typedMonths!, CountUnit.periods),
      day: '${accountForm.due} 日',
      onPrincipal: () => _amount(principalField, '本金'),
      onOwed: () => _amount(balanceField, '目前尚欠'),
      onRate: () => _number(
        title: '年利率',
        glyph: Glyph.gauge,
        color: color,
        controller: rateField,
        suffix: '%',
        picks: const ['1.5', '2', '2.5', '3', '5', '8'],
        decimals: 3,
      ),
      onMonths: () => _number(
        title: '期數',
        glyph: Glyph.hourglass,
        color: color,
        controller: monthsField,
        suffix: '期',
        picks: const ['12', '24', '36', '60', '84', '120', '240', '360'],
        label: (v) => int.parse(v) % 12 == 0 && int.parse(v) >= 24
            ? '${int.parse(v) ~/ 12} 年'
            : '$v 期',
      ),
      onDay: () => pickDay(false),
      start: switch (accountForm.start) {
        final day? => formatYMd(day),
        null => LoanFormWords.startUnset,
      },
      onStart: pickStart,
      periodsLabel: accountForm.periodsAsLeft
          ? LoanFormWords.periodsLeft
          : LoanFormWords.periodsPaid,
      periods: accountForm.periods.trim().isEmpty
          ? LoanFormWords.periodsUnset(accountForm.inferredPeriods)
          : countOf(accountForm.periodsTyped ?? 0, CountUnit.periods),
      onPeriods: () => _periods(color),
    );
  }

  /// The panel to type the periods paid in, or the periods left:
  /// the loan's own count, which its page's figures all read. Closed
  /// without 完成, the count is as it was.
  Future<void> _periods(Color color) async {
    final typed = accountForm.periods;
    final asLeft = accountForm.periodsAsLeft;
    final picked = await showPanel<String>(
      context,
      (context) => _NumberPanel(
        glyph: Glyph.hourglass,
        color: color,
        title: LoanFormWords.periods,
        initial: typed,
        suffix: CountUnit.periods.word,
        picks: const [],
        ways: (
          names: const [LoanFormWords.paidWay, LoanFormWords.leftWay],
          at: asLeft ? 1 : 0,
          turn: (typed) {
            setFields(() {
              accountForm.periods = typed;
              accountForm.turnPeriods();
            });
            return accountForm.periods;
          },
        ),
      ),
    );
    if (!mounted) return;
    setFields(() {
      if (picked == null && accountForm.periodsAsLeft != asLeft) {
        accountForm.turnPeriods();
      }
      accountForm.periods = picked?.trim() ?? typed;
    });
  }

  /// 從哪扣款, and 撥款到 for a new loan: the accounts it is paid from
  /// and went into.
  Widget _loanAccounts(Account? old) {
    final ledger = widget.ledger;
    final payFrom = accountForm.payFrom;
    final fund = accountForm.fundInto;
    final payer = payFrom != null && ledger.accounts.contains(payFrom)
        ? ledger.account(payFrom)
        : null;
    final into = fund != null && ledger.accounts.contains(fund)
        ? ledger.account(fund)
        : null;
    return Row(
      children: [
        Expanded(
          child: AccountBlock(
            label: '從哪扣款',
            account: payer,
            empty: '不指定',
            onTap: _pickPayFrom,
          ),
        ),
        if (old == null) ...[
          const SizedBox(width: Space.s2),
          Expanded(
            child: AccountBlock(
              label: '撥款到',
              account: into,
              empty: '只記欠款',
              onTap: pickFund,
            ),
          ),
        ],
      ],
    );
  }

  /// How the loan is paid back: even payments, even principal, or interest
  /// only.
  Widget _repayChoice(Color color) => BigSegments(
    items: [
      for (final repay in LoanRepay.values)
        (
          switch (repay) {
            LoanRepay.even => Glyph.calendar,
            LoanRepay.principal => Glyph.pie,
            LoanRepay.interest => Glyph.coins,
          },
          repayName(repay),
          color,
        ),
    ],
    selected: accountForm.repay.index,
    onChanged: (i) => setFields(() => accountForm.repay = LoanRepay.values[i]),
  );

  /// Opens the calculator on [controller]'s amount.
  Future<void> _amount(TextEditingController controller, String title) async {
    final value = await showCalculator(
      context,
      title: title,
      initial: parseAmount(controller.text, scale: 0).minorOrNull ?? 0,
      color: AppColors.accent,
    );
    if (value != null) controller.text = '$value';
  }

  /// A panel in the middle with the usual values to tap and a field for
  /// any other.
  Future<void> _number({
    required String title,
    required Glyph glyph,
    required Color color,
    required TextEditingController controller,
    required String suffix,
    required List<String> picks,
    String Function(String)? label,
    int decimals = 0,
  }) async {
    final picked = await showPanel<String>(
      context,
      (context) => _NumberPanel(
        glyph: glyph,
        color: color,
        title: title,
        initial: controller.text,
        suffix: suffix,
        picks: picks,
        label: label,
        decimals: decimals,
      ),
    );
    if (picked != null && mounted) controller.text = picked.trim();
  }

  Future<void> _pickPayFrom() async {
    final ledger = widget.ledger;
    final picked = await pickOption<String>(
      context,
      title: '從哪扣款',
      selected: accountForm.payFrom ?? '',
      columns: 3,
      options: [
        const Option('', '不指定', Glyph.other, AppColors.faint),
        ...accountOptions(
          ledger,
          currency: homeCode,
          where: (a) => !a.kind.isDebt && a.kind != AccountKind.receivable,
        ),
      ],
    );
    if (picked == null || !mounted) return;
    setFields(() => accountForm.payFrom = picked.isEmpty ? null : picked);
  }
}

/// The panel for a loan's rate or months: preset pills over a field to
/// type another on the app's own keys. It owns its text controller, so the controller lives
/// until the panel has finished closing, not only until it pops.
class _NumberPanel extends StatefulWidget {
  const _NumberPanel({
    required this.glyph,
    required this.color,
    required this.title,
    required this.initial,
    required this.suffix,
    required this.picks,
    this.label,
    this.ways,
    this.decimals = 0,
  });

  final Glyph glyph;
  final Color color;
  final String title;
  final String initial;
  final String suffix;
  final List<String> picks;
  final String Function(String)? label;

  /// How many decimals may be typed.
  final int decimals;

  /// The two ways the number can be typed, the one it opens on, and what
  /// turning to the other makes of what is typed.
  final ({List<String> names, int at, String Function(String) turn})? ways;

  @override
  State<_NumberPanel> createState() => _NumberPanelState();
}

class _NumberPanelState extends State<_NumberPanel> {
  late final _typed = TextEditingController(text: widget.initial)
    ..addListener(() => setState(() {}));
  late int _way = widget.ways?.at ?? 0;

  /// At most three figures before the point: months, or a percentage.
  late final _plain = [
    PlainNumberFormatter(whole: 3, decimals: widget.decimals),
  ];

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CenterPanel(
    glyph: widget.glyph,
    color: widget.color,
    title: widget.title,
    body: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (widget.ways case final ways?)
              for (final (i, name) in ways.names.indexed)
                ChoicePill(
                  label: name,
                  selected: i == _way,
                  onTap: i == _way
                      ? null
                      : () {
                          _way = i;
                          _typed.text = ways.turn(_typed.text);
                          setState(() {});
                        },
                ),
            for (final v in widget.picks)
              ChoicePill(
                label: widget.label?.call(v) ?? '$v${widget.suffix}',
                selected: _typed.text.trim() == v,
                onTap: () => Navigator.of(context).pop(v),
              ),
          ],
        ),
        const SizedBox(height: Space.s4),
        TextField(
          controller: _typed,
          autofocus: true,
          keyboardType: PadTyping.keyboard,
          inputFormatters: _plain,
          onSubmitted: (v) => Navigator.of(context).pop(v),
          style: const TextStyle(
            fontSize: TextSize.large,
            fontWeight: FontWeight.w800,
          ),
          decoration: InputDecoration(
            hintText: '其他',
            hintMaxLines: hintLines(context),
            suffixText: widget.suffix,
            filled: true,
            fillColor: AppColors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(Radii.large),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        // The caret's own handle under the field stays off the keys.
        const SizedBox(height: Space.s4),
        NumberKeys(
          field: _typed,
          decimal: widget.decimals > 0,
          formatters: _plain,
        ),
      ],
    ),
    actions: [
      PanelButton(Words.cancel, onTap: () => Navigator.of(context).pop()),
      PanelButton(
        Words.done,
        color: AppColors.accent,
        onTap: () => Navigator.of(context).pop(_typed.text),
      ),
    ],
  );
}
