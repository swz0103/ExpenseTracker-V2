import 'package:core/foundation_values.dart' show Currency;
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show listEquals;

import '../../../core/design_system/dialogs.dart';
import '../../../core/design_system/glyphs.dart';
import '../../../core/widgets/icons.dart';
import '../../../core/design_system/theme.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/ledger/ledger.dart';
import '../../../core/widgets/pickers.dart';
import '../model/account_form.dart';
import '../ui/account_card.dart' show cardKindLabel;
import '../ui/accounts.dart' show walletKinds;
import '../../../core/widgets/shown_amounts.dart';
import '../../../core/design_system/shape.dart';
import '../../../core/design_system/spacing.dart';
import '../../../core/formatting/words.dart';
import '../../../core/messages/done_messages.dart';
import '../../../core/messages/trash_messages.dart';
import '../../../core/messages/validation_messages.dart'
    show kindChangeInUseWords, kindChangeQuestion;
import 'account_editor.dart';
import 'loan_fields.dart';
import 'account_editor_edit_card.dart';

class AccountEditorState extends State<AccountEditor> {
  late final oldAccount = widget.account;

  /// The fields and what saving does.
  late final accountForm = AccountForm(widget.ledger, old: oldAccount)
    ..kind = oldAccount?.kind ?? widget.kind ?? AccountKind.bank;

  /// The fields as the form opened, to ask before leaving changes (D83).
  late final List<Object?> _opened;

  @override
  void initState() {
    super.initState();
    if (widget.currency case final currency? when oldAccount == null) {
      accountForm.currency = currency;
    }
    _opened = accountForm.fields;
  }

  late final TextEditingController principalField =
      TextEditingController(text: accountForm.principal)..addListener(
        () => setState(() => accountForm.principal = principalField.text),
      );

  /// A loan's form: no kinds, marks or currencies, but what was borrowed
  /// and, for a new one, where the money went.
  bool get _loanForm => accountForm.kind == AccountKind.loan;
  // The card on top shows what is typed as it is typed.
  late final TextEditingController nameField =
      TextEditingController(text: accountForm.name)..addListener(
        () => setState(() {
          accountForm.name = nameField.text;
          shownProblem = null;
        }),
      );

  /// Why 儲存 did nothing, said above it.
  String? shownProblem;
  late final TextEditingController balanceField = TextEditingController(
    text: accountForm.balance,
  )..addListener(() => setState(() => accountForm.balance = balanceField.text));
  late final TextEditingController _limit = TextEditingController(
    text: accountForm.limit,
  )..addListener(() => setState(() => accountForm.limit = _limit.text));

  late final TextEditingController discountField =
      TextEditingController(text: accountForm.discount)..addListener(
        () => setState(() => accountForm.discount = discountField.text),
      );

  late final TextEditingController rateField = TextEditingController(
    text: accountForm.rate,
  )..addListener(() => setState(() => accountForm.rate = rateField.text));
  late final TextEditingController monthsField = TextEditingController(
    text: accountForm.months,
  )..addListener(() => setState(() => accountForm.months = monthsField.text));

  /// The currencies offered in the row; the rest open from 更多.
  static const _common = [homeCode, 'USD', 'JPY', 'EUR', 'CNY'];

  /// Lets the loan's fields in the part file set state.
  void setFields(VoidCallback change) => setState(change);

  @override
  void dispose() {
    nameField.dispose();
    balanceField.dispose();
    principalField.dispose();
    _limit.dispose();
    discountField.dispose();
    rateField.dispose();
    monthsField.dispose();
    super.dispose();
  }

  void saveAccount() {
    final problem = accountForm.problem;
    if (problem != null) {
      setState(() => shownProblem = problem);
      return;
    }
    if (accountForm.save()) EditGuard.close(context);
  }

  /// Archives the account, or brings it back, told with 復原 (D82). One
  /// with money left is settled first ([settleAndArchive]): its balance
  /// moves to the account picked, and 復原 takes that back too.
  Future<void> archiveAccount() async {
    final old = oldAccount;
    if (old == null) return;
    final ledger = widget.ledger;
    if (!old.archived) {
      if (await settleAndArchive(context, ledger, old) && mounted) {
        EditGuard.close(context, true);
      }
      return;
    }
    final undo = ledger.accountCommands.setArchived(old.id, archived: false);
    if (undo != null) showUndo(context, DoneWords.unarchived(old.name), undo);
    EditGuard.close(context, false);
  }

  /// Deletes the account. Nothing in the trash naming it: not asked
  /// first, told with 復原 (D82). Deleted entries in the trash that name
  /// it go for good with it, which cannot be undone: asked first (D78).
  Future<void> deleteAccount() async {
    final old = oldAccount;
    if (old == null) return;
    final ledger = widget.ledger;
    final commands = ledger.accountCommands;
    final trashed = commands.trashedNaming(old.id);
    if (trashed.isNotEmpty) {
      final ok = await confirm(
        context,
        '刪除「${old.name}」？',
        Words.delete,
        danger: true,
        body: trashedNamingNote(trashed.length),
      );
      if (!ok || !mounted) return;
      ledger.entryCommands.discardTrashed(trashed);
    }
    final undo = commands.removeAccount(old.id);
    if (undo != null) {
      if (trashed.isEmpty) {
        showUndo(context, DoneWords.deleted(old.name), undo);
      } else {
        showNote(context, DoneWords.deleted(old.name));
      }
    }
    EditGuard.close(context, true);
  }

  Future<void> pickDay(bool closing) async {
    final picked = await showSheet<int>(
      context,
      (context) => Padding(
        padding: const EdgeInsets.fromLTRB(Space.s4, 0, Space.s4, Space.s5),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              closing ? '結帳日' : '繳款日',
              style: const TextStyle(
                fontSize: TextSize.title,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: Space.s3),
            GridView.count(
              crossAxisCount: 7,
              shrinkWrap: true,
              mainAxisSpacing: 6,
              crossAxisSpacing: 6,
              children: [
                for (var day = 1; day <= 28; day++)
                  AccountDayKey(
                    day: day,
                    picked:
                        day ==
                        (closing ? accountForm.closing : accountForm.due),
                    onTap: () => Navigator.of(context).pop(day),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
    if (picked == null) return;
    setState(() {
      if (closing) {
        accountForm.closing = picked;
      } else {
        accountForm.due = picked;
      }
    });
  }

  /// The kinds the form offers: those of 我的帳戶, and the account's own
  /// when it is of another.
  List<AccountKind> get _kinds {
    final old = oldAccount;
    return [
      for (final kind in walletKinds)
        // No card for an account kept in another currency (D125).
        if (accountForm.kindOffered(kind)) kind,
      if (old != null && !walletKinds.contains(old.kind)) old.kind,
    ];
  }

  /// The six marks shown for the kind, with the account's own in the
  /// last place when it is not one of them.
  List<String> get _usual {
    final usual = usualAccountIcons(accountForm.kind);
    final own = accountForm.icon;
    if (usual.isEmpty) return own == null ? const [] : [own];
    if (own == null || usual.contains(own)) return usual;
    return [...usual.take(usual.length - 1), own];
  }

  /// A centre panel of colours: the kind's own first, then the others.
  Future<void> _pickColor() async {
    final picked = await showPanel<int>(
      context,
      (context) => CenterPanel(
        glyph: Glyph.sparkle,
        color: accountColor(previewAccount),
        title: '卡片顏色',
        // 48 dp to tap each, 56 apart as the 44 dp dots were.
        body: Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: [
            SwatchButton(
              color: accountKindColor(accountForm.kind),
              label: '預設',
              selected: accountForm.color == null,
              onTap: () => Navigator.of(context).pop(-1),
            ),
            for (final c in AppColors.categoryColors)
              SwatchButton(
                color: shownColor(c),
                selected: accountForm.color == c.toARGB32(),
                onTap: () => Navigator.of(context).pop(c.toARGB32()),
              ),
          ],
        ),
        actions: [
          PanelButton(Words.cancel, onTap: () => Navigator.of(context).pop()),
        ],
      ),
    );
    if (picked == null || !mounted) return;
    setState(() => accountForm.color = picked == -1 ? null : picked);
  }

  /// Every currency in a panel, for those not in the row.
  Future<void> _moreCurrencies() async {
    final picked = await pickOption<String>(
      context,
      title: '幣別',
      selected: accountForm.currency,
      options: [
        for (final code in Currency.supported)
          Option(code, code, Glyph.exchange, accountColor(previewAccount)),
      ],
    );
    if (picked != null && mounted) {
      setState(() => accountForm.currency = picked);
    }
  }

  Future<void> _moreIcons() async {
    final color = accountColor(previewAccount);
    final shown = accountForm.icon ?? kindIcon(accountForm.kind).name;
    final picked = await showSheet<String>(
      context,
      (context) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Space.s4, 0, Space.s4, Space.s5),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              '選圖示',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: TextSize.title,
                fontWeight: FontWeight.w700,
              ),
            ),
            for (final (group, marks) in accountIconGroups) ...[
              Padding(
                padding: const EdgeInsets.only(top: Space.s4, bottom: Space.s2),
                child: Text(group, style: accentLabel),
              ),
              // Each row as tall as its words: with large text a name
              // no longer spills out of a cell of fixed height.
              CardGrid(columns: 4, gap: 0, [
                for (final (key, name) in marks)
                  TapArea(
                    label: name,
                    selected: key == shown,
                    onTap: () => Navigator.of(context).pop(key),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: Space.s2),
                      child: Column(
                        children: [
                          IconChoiceSquare(
                            icon: iconFor(key),
                            color: color,
                            selected: key == shown,
                          ),
                          const SizedBox(height: Space.s1),
                          Text(
                            name,
                            textAlign: TextAlign.center,
                            style: mutedTiny,
                          ),
                        ],
                      ),
                    ),
                  ),
              ]),
            ],
          ],
        ),
      ),
    );
    if (picked != null && mounted) setState(() => accountForm.icon = picked);
  }

  Future<void> pickFund() async {
    final ledger = widget.ledger;
    final picked = await pickOption<String>(
      context,
      title: '撥款到',
      selected: accountForm.fundInto ?? '',
      columns: 3,
      options: [
        const Option('', '不入帳', Glyph.loan, AppColors.investment),
        ...accountOptions(
          ledger,
          currency: homeCode,
          where: (a) => !a.kind.isDebt && a.kind != AccountKind.receivable,
        ),
      ],
    );
    if (picked == null || !mounted) return;
    setState(() => accountForm.fundInto = picked.isEmpty ? null : picked);
  }

  /// 算進負債與淨資產, or 計入資產與淨資產, as a whole row.
  Widget get countedRow {
    final label = _loanForm ? '算進負債與淨資產' : '計入資產與淨資產';
    return FormGroup(
      child: ToggleRow(
        value: accountForm.counted,
        onChanged: (on) => setState(() => accountForm.counted = on),
        label: label,
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(fontSize: TextSize.body),
              ),
            ),
            TickSwitch(
              value: accountForm.counted,
              label: label,
              onChanged: (on) => setState(() => accountForm.counted = on),
            ),
          ],
        ),
      ),
    );
  }

  /// 圖示: the marks most used for its kind, and 更多 for every one.
  Widget _iconGroup(Color color) {
    final shownIcon = accountForm.icon ?? kindIcon(accountForm.kind).name;
    return FormGroup(
      title: '圖示',
      child: Row(
        children: [
          for (final key in _usual)
            Expanded(
              child: IconChoiceButton(
                icon: accountMark(key) ?? kindIcon(accountForm.kind),
                label: '圖示：${accountIconName(key)}',
                color: color,
                selected: key == shownIcon,
                size: 40,
                background: AppColors.white,
                onTap: () => setState(() => accountForm.icon = key),
              ),
            ),
          Expanded(
            child: TapArea(
              label: '更多圖示',
              onTap: _moreIcons,
              child: Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.white,
                  borderRadius: BorderRadius.circular(Radii.medium),
                ),
                padding: const EdgeInsets.all(Space.half),
                // As large as the phone's text, until the square beside the
                // icons is full.
                child: const FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '更多',
                    style: TextStyle(
                      fontSize: TextSize.caption,
                      fontWeight: FontWeight.w700,
                      color: AppColors.muted,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// What a kind's pill reads.
  static String _kindLabel(AccountKind kind) => switch (kind) {
    AccountKind.bank => '銀行',
    AccountKind.wallet => '支付',
    _ => groupName(kind),
  };

  /// 類型: the kinds of 我的帳戶 as pills. An account with records keeps
  /// its kind, said under them (D125).
  Widget _kindGroup() {
    final locked = accountForm.kindLocked;
    return FormGroup(
      title: '類型',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              for (final (i, kind) in _kinds.indexed) ...[
                if (i > 0) const SizedBox(width: Space.s2),
                Expanded(
                  child: ChoicePill(
                    label: _kindLabel(kind),
                    selected: kind == accountForm.kind,
                    background: AppColors.white,
                    onTap: locked ? null : () => _pickKind(kind),
                  ),
                ),
              ],
            ],
          ),
          if (locked)
            Padding(
              padding: const EdgeInsets.only(top: Space.s2),
              child: Text(kindChangeInUseWords, style: mutedSmall),
            ),
        ],
      ),
    );
  }

  /// [kind] picked. An account already kept starts over as it, asked
  /// first (D125); its balance and limit fields show the fresh start.
  Future<void> _pickKind(AccountKind kind) async {
    if (accountForm.asksBeforeKind(kind)) {
      final (title, action, body) = kindChangeQuestion(_kindLabel(kind));
      final ok = await confirm(context, title, action, body: body);
      if (!ok || !mounted) return;
    }
    setState(() {
      accountForm.changeKind(kind);
      if (balanceField.text != accountForm.balance) {
        balanceField.text = accountForm.balance;
      }
      if (_limit.text != accountForm.limit) _limit.text = accountForm.limit;
    });
  }

  /// 幣別: the usual currencies, and 更多 for every one.
  Widget _currencyGroup() {
    return FormGroup(
      title: '幣別',
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final code in [
              ..._common,
              if (!_common.contains(accountForm.currency)) accountForm.currency,
            ]) ...[
              ChoicePill(
                label: code == homeCode ? '新台幣' : code,
                selected: code == accountForm.currency,
                background: AppColors.white,
                onTap: () => setState(() => accountForm.currency = code),
              ),
              const SizedBox(width: Space.s2),
            ],
            ChoicePill(
              label: '更多',
              selected: false,
              background: AppColors.white,
              onTap: _moreCurrencies,
            ),
          ],
        ),
      ),
    );
  }

  /// 結帳日 and 繳款日 of a credit card, side by side.
  Widget _cardDays() {
    return CardRow([
      FigureCard(
        color: AppColors.card,
        icon: Glyph.calendar,
        label: '結帳日',
        value: '每月 ${accountForm.closing} 日',
        size: TextSize.body,
        onTap: () => pickDay(true),
      ),
      FigureCard(
        color: AppColors.card,
        icon: Glyph.calendar,
        label: '繳款日',
        value: '每月 ${accountForm.due} 日',
        size: TextSize.body,
        onTap: () => pickDay(false),
      ),
    ]);
  }

  /// The fields of an account other than a loan, top to bottom.
  List<Widget> _accountFields(Account? old, Color color) {
    return [
      Text(
        old == null ? '新增帳戶' : '編輯帳戶',
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: TextSize.heading,
          fontWeight: FontWeight.w700,
        ),
      ),
      const SizedBox(height: Space.s3),
      AccountEditCard(
        color: color,
        icon: accountIcon(previewAccount),
        kind: cardKindLabel(previewAccount),
        name: nameField,
        balance: balanceField,
        balanceLabel: accountForm.kind.isDebt ? '目前欠款' : '目前餘額',
        balanceError: accountForm.balanceProblem,
        onColor: _pickColor,
      ),
      _kindGroup(),
      _iconGroup(color),
      if (old == null && accountForm.foreignAllowed) _currencyGroup(),
      if (accountForm.kind == AccountKind.card) _cardDays(),
      if (accountForm.kind == AccountKind.card)
        FormGroup(
          title: '信用額度',
          child: AccountField(
            controller: _limit,
            hint: '額度',
            number: true,
            error: accountForm.limitProblem,
          ),
        ),
      if (accountForm.trades) discountGroup(),
      countedRow,
      buttons(old),
      if (old != null)
        Padding(
          padding: const EdgeInsets.only(top: Space.s2),
          child: Text(
            '目前 ${widget.ledger.moneyIn(widget.ledger.balanceService.balance(old.id), old.currency)}',
            textAlign: TextAlign.center,
            style: mutedSmall,
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final old = oldAccount;
    final color = accountColor(previewAccount);
    return EditGuard(
      changed: !listEquals(accountForm.fields, _opened),
      child: SingleChildScrollView(
        physics: const FitScrollPhysics(16),
        padding: const EdgeInsets.fromLTRB(Space.s4, 0, Space.s4, Space.s4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: _loanForm ? loanFields(old) : _accountFields(old, color),
        ),
      ),
    );
  }
}
