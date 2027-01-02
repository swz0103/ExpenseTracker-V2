import 'dart:async';

import 'package:core/constants/category_colors.dart';

import 'package:design/dialogs.dart';
import 'package:design/display/amount.dart';
import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:design/design_system.dart';

import '../../../core/ledger/ledger.dart';
import '../../../core/ledger/trading.dart';
import '../../../core/widgets/calculator.dart';
import '../../../core/widgets/pickers.dart';
import '../../../core/widgets/pickers_days.dart';

import 'package:design/popover.dart';

import '../model/compose_form.dart';
import '../../../core/messages/installment_messages.dart';
import '../../../core/messages/problem_messages.dart';
import '../../../core/messages/trade_messages.dart';
import '../../../core/messages/validation_messages.dart' show newCategoryTitle;
import '../../../core/messages/scan_messages.dart';
import '../../../core/platform/scan.dart';
import '../../../core/widgets/shown_amounts.dart';

import 'package:ledger_import_export/ledger_import_export.dart';
import 'package:ledger_trade_costs/rules/instruments.dart'
    show quotedInForeignCurrency;

import 'compose_widgets.dart';
import 'holding_choices.dart';

import 'package:design/words/words.dart';

import 'composer_state.dart';

// The choices the form opens: amount, day, account, category, holding,
// merchant, tags and instalments; and what it takes in from outside, an
// invoice scanned and a receipt photo left over.

extension ComposerPickers on ComposerState {
  /// Makes a new category of the tab's kind and keeps it; its name, or
  /// null when cancelled or refused, which is said in the form: a note
  /// under the sheet would go unseen.
  Future<String?> makeCategory() async {
    final income = form.tab == ComposeMode.income;
    final count = composerLedger.categories.all.length;
    final made = await widget.categoryEditor(
      context,
      title: newCategoryTitle(income: income),
      initial: Category(
        '',
        income ? 'income' : 'other',
        nextCategoryColor(count),
        income: income,
      ),
      colors: AppColors.categoryColors,
      ledger: composerLedger,
    );
    if (made == null) return null;
    if (!composerLedger.categoryCommands.addCategory(made)) {
      sayNote(describeProblem(const NameTaken()));
      return null;
    }
    return made.name.trim();
  }

  Future<int?> askAmount(
    String title,
    int initial, {
    String unit = homeCode,
    String? drop,
  }) {
    return showCalculator(
      context,
      title: title,
      initial: initial,
      color: color,
      unit: unit,
      drop: drop,
    );
  }

  Future<void> typeAmount() async {
    final value = await askAmount('輸入金額', form.amount, unit: form.currency);
    if (value == null) return;
    update(() {
      form.setAmount(value);
      // It takes the place of what the keypad under the form had typed,
      // and of what that was refused for.
      typing.keys = null;
      shownProblem = null;
    });
  }

  Future<void> chooseDate() async {
    Set<DateTime> marksOf(int year, int month) => {
      // Exception to as-of-today: the date picker marks every day something is
      // written on, in each month it pages to.
      for (final e in composerLedger.entries.inMonth(year, month)) e.date,
    };
    DayChoices choices(void Function(DateTime) done) => DayChoices(
      selected: form.date,
      // Spending, income and transfers may be 預定, up to the write
      // rules' limit; shares change hands on the day they do.
      latest: form.mode == ComposeMode.investment
          ? composerLedger.today
          : latestEntryDay(composerLedger.today),
      today: composerLedger.today,
      marksOf: marksOf,
      color: color,
      onPick: done,
    );
    // Over the form, just above the keypad, while there is one; a trade
    // opens the calendar in the form's place.
    // Opened with the sheet, as 改日期 does, it waits for the sheet to
    // be in place, so the calendar stands above where the keypad stops.
    if (padShown) await settled(context);
    if (!mounted) return;
    final day = padShown
        ? await showPopover<DateTime>(
            context,
            above: typing.heightIn(context),
            build: choices,
          )
        : await openPage<DateTime>(Words.date, choices);
    if (day != null) update(() => form.date = day);
  }

  /// An open account; for a refund, one in the purchase's currency.
  Future<String?> chooseAccount(String title, String selected) {
    final refunded = form.refundedPurchase;
    final currency = refunded == null
        ? null
        : composerLedger.account(refunded.account).currency;
    return openPage<String>(
      title,
      (done) => AccountChoices(
        ledger: composerLedger,
        selected: selected,
        currency: currency,
        ring: color,
        onPick: done,
      ),
    );
  }

  /// A category from them all; 新增 at the end makes one and gives it.
  Future<String?> chooseCategory(String? selected) async {
    final income = form.tab == ComposeMode.income;
    const adding = '';
    final picked = await openPage<String>(
      income ? '收入分類' : '支出分類',
      (done) => OptionGrid<String>(
        options: [
          ...categoryOptions(composerLedger, income: income),
          if (!viewing)
            const Option(adding, Words.add, Glyph.add, AppColors.muted),
        ],
        selected: selected,
        ring: color,
        onPick: done,
      ),
    );
    if (picked != adding) return picked;
    return newCategory();
  }

  Future<void> chooseHolding() async {
    final picked = await openPage<String>(
      '標的',
      (done) => HoldingChoices(
        holdings: composerLedger.holdings,
        shares: composerLedger.shares,
        selected: form.holding,
        onPick: done,
        onAdd: viewing ? null : () => done(''),
      ),
    );
    if (picked == null) return;
    if (picked.isEmpty) return _newHolding();
    update(() => form.holding = picked);
  }

  Future<void> _newHolding() async {
    final typed = await askText(context, '新增標的代號');
    if (typed == null) return;
    final code = tidyCode(typed);
    if (code.isEmpty) return;
    update(() => form.holding = code);
    if (!quotable(code) && mounted) {
      showNote(
        context,
        quotedInForeignCurrency(code)
            ? TradeWords.foreignPrice(code)
            : TradeWords.noPrice(code),
      );
    }
  }

  Future<void> chooseMerchant() async {
    final picked = await openPage<String>(
      Words.merchant,
      (done) => MerchantPicker(
        known: composerLedger.nameService.merchantPicks,
        initial: form.merchant,
        onDone: done,
      ),
    );
    if (picked == null) return;
    update(() => form.pickMerchant(picked));
  }

  Future<void> chooseTags() async {
    final picked = await openPage<List<String>>(
      Words.tag,
      (done) => TagPicker(
        known: composerLedger.nameService.tags,
        initial: form.tags,
        onDone: done,
      ),
    );
    if (picked != null) update(() => form.tags = picked);
  }

  Future<void> chooseInstallments() async {
    final picked = await openPage<int>(
      '分期付款',
      (done) => OptionGrid<int>(
        selected: form.installments,
        columns: 3,
        ring: color,
        onPick: done,
        options: [
          for (final n in installmentChoices)
            Option(
              n,
              n == 0 ? '不分期' : countOf(n, CountUnit.periods),
              Glyph.card,
              AppColors.muted,
            ),
        ],
      ),
    );
    if (picked != null) update(() => form.installments = picked);
  }

  /// A receipt photo the camera took while the phone closed the app goes
  /// with the next new entry.
  Future<void> takeLeftoverPhoto() async {
    final photos = widget.photos;
    if (photos == null || widget.entry != null || form.refunded != null) {
      return;
    }
    // One that cannot be taken back is told by the phone's side.
    final name = await photos.takeLeftover();
    if (name == null || !mounted) return;
    update(() => form.receipt = name);
  }

  /// 掃發票: reads a paper e-invoice's left QR code (and its right one when
  /// the items go on there) and fills the form: the day, the total, its
  /// items and number in the note, tagged 發票, and a category guessed from
  /// the items. One already in the book is said, not filled again. When
  /// the right code cannot be read, the left one still fills the form.
  Future<void> scanPaperInvoice() async {
    if (widget.scan == null) return;
    final left = await _scanCode();
    if (left == null || !mounted) return;
    var invoice = InvoiceQr.parse(left);
    if (invoice == null) {
      sayNote(InvoiceMessages.notLeft);
      return;
    }
    if (invoiceRecorded(
      composerLedger.entries.inMonth,
      invoice.date,
      invoice.number,
    )) {
      sayNote(InvoiceMessages.recorded(invoice.number));
      return;
    }
    if (invoice.wantsMore) {
      sayNote(InvoiceMessages.scanRight);
      final right = await _scanCode();
      if (right != null) invoice = invoice.withRight(right);
    }
    if (!mounted) return;
    final scanned = invoice;
    update(() => form.fillInvoice(scanned));
    // The right code failed: what the left one gives is filled in, and
    // the person is told the items are missing; every field stays theirs
    // to change.
    if (scanned.wantsMore) sayNote(InvoiceMessages.filledWithoutItems);
  }

  /// One code from the scanner; null when there is none, the person
  /// having closed it or the scanner having failed, which is said in the
  /// form with what to do next (the fault itself is in the error log).
  /// While the phone still has to fetch the scanner, the form says so.
  Future<String?> _scanCode() async {
    final scan = widget.scan;
    if (scan == null) return null;
    final outcome = await scan(
      preparing: () => sayNote(ScanMessages.preparing),
    );
    // The wait is over, however it ended.
    if (shownProblem == ScanMessages.preparing) {
      update(() => shownProblem = null);
    }
    switch (outcome) {
      case ScanRead(:final text):
        return text;
      case ScanClosed():
        return null;
      case ScanFailed(:final failure):
        sayNote(ScanMessages.failure(failure));
        return null;
    }
  }
}
