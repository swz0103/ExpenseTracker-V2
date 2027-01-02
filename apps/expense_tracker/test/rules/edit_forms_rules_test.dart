import 'package:flutter_test/flutter_test.dart';

import '../support/layout.dart';

/// Every edit form has 取消, and leaving it with changes asks
/// 要捨棄修改嗎？ first, through the one guard (the design
/// system's edit_guard.dart). The forms are listed here; any other file that
/// holds typed or chosen values in a State (under a `forms/` folder, or
/// with a text field) is either one of them or says below why it is not.
void main() {
  test('every edit form is guarded and has 取消', () {
    final missing = <String>[];
    for (final MapEntry(key: path, value: cancel) in _forms.entries) {
      final text = Layout.fileOf(path).readAsStringSync();
      if (!text.contains('EditGuard(')) missing.add('$path: no EditGuard');
      if (cancel != null &&
          !Layout.fileOf(cancel).readAsStringSync().contains('CancelButton(')) {
        missing.add('$path: no CancelButton in $cancel');
      }
      // Closing past the guard would ask 要捨棄修改嗎？ after a save.
      if (RegExp(r'Navigator\.of\(context\)\.pop\(').hasMatch(text) &&
          !_ownPickers.contains(path)) {
        missing.add('$path: leaves with Navigator.pop, not EditGuard.close');
      }
    }
    expect(missing, isEmpty);
  });

  test('no form goes unlisted', () {
    final found = <String>[];
    for (final f in Layout.screenFiles()) {
      final text = f.readAsStringSync();
      final holds =
          text.contains('extends State<') &&
          (f.path.contains('/forms/') ||
              text.contains('TextEditingController(') ||
              text.contains('TextField('));
      if (!holds) continue;
      final path = Layout.shortPath(f.path);
      if (_forms.containsKey(path) || _notForms.containsKey(path)) continue;
      found.add(path);
    }
    expect(
      found,
      isEmpty,
      reason:
          'Guard each with EditGuard and list it in _forms, or say in '
          '_notForms why it is not an edit form',
    );
  });

  test('the lists name files that exist', () {
    for (final path in [
      ..._forms.keys,
      ..._forms.values.nonNulls,
      ..._notForms.keys,
    ]) {
      expect(Layout.fileOf(path).existsSync(), isTrue, reason: path);
    }
  });
}

/// The edit forms, each with the file that shows its 取消.
const _forms = <String, String?>{
  'features/accounts/forms/account_editor_state.dart':
      'features/accounts/forms/account_editor_edit_card.dart',
  'features/categories/forms/category_editor.dart':
      'features/categories/forms/category_editor.dart',
  'features/entries/forms/composer_state.dart':
      'features/entries/forms/form_foot.dart',
  'features/recurring/forms/recurring_editor.dart':
      'features/recurring/forms/recurring_editor.dart',
  'features/tags/ui/tag_page.dart': 'features/tags/ui/tag_page.dart',
  'modules/goals/lib/src/feature/goal_editor.dart':
      'modules/goals/lib/src/feature/goal_editor.dart',
  'modules/lottery/lib/src/feature/numbers_editor.dart':
      'modules/lottery/lib/src/feature/numbers_editor.dart',
  'modules/investments/lib/src/feature/past_trade_sheet.dart':
      'modules/investments/lib/src/feature/past_trade_sheet.dart',
  // 對帳 and every amount: a keypad with no 取消 of its own (an open
  // decision); what was typed is asked about before it goes.
  'core/widgets/calculator.dart': null,
  // Any other number: the same kind of keypad.
  'packages/design/lib/number_pad.dart': null,
};

/// Forms whose file also opens small pickers of its own, which close
/// their own sheet with Navigator.pop.
const _ownPickers = <String>{
  'features/accounts/forms/account_editor_state.dart',
  'features/tags/ui/tag_page.dart',
};

/// Files holding typed or chosen values that are not edit forms, and why.
const _notForms = <String, String>{
  'modules/investments/lib/src/feature/stock_picker.dart':
      'a list searched, which keeps nothing until one is chosen',
  'modules/investments/lib/src/feature/statement_password.dart':
      'the password of a statement, which opens it and is not kept',
  'features/entries/forms/compose_chips.dart':
      'a part of the entry form, which is guarded; its one state is how far '
      'a row of words is scrolled',
  'features/entries/forms/holding_cards.dart':
      'a choice inside the entry form, which is guarded; its one state is '
      'how far the holdings are scrolled',
  'features/accounts/forms/loan_fields.dart':
      'a one-field panel inside the account form, with 取消',
  'features/entries/forms/fields_fold.dart':
      'a part of the entry form, which is guarded; it holds nothing',
  'features/entries/forms/holding_choices.dart':
      'a choice inside the entry form, which is guarded',
  'features/entries/forms/entry_view_card.dart':
      'an entry looked at; its one state is whether the title shows whole',
  'features/entries/forms/merchant_tag_pickers.dart':
      'a choice inside the entry form, which is guarded',
  'features/entries/forms/people_choices.dart':
      'a choice inside the entry form, which is guarded',
  'features/overview/forms/overview_editor.dart':
      'keeps each change as it is made; nothing to lose',
  'features/recurring/forms/recurring_repeat.dart':
      'sheets changing the recurring form as they go, which is guarded',
  'features/entries/ui/entries_filter_sheet.dart':
      'a filter, applied or not; nothing kept',
  'core/widgets/icon_picker.dart': 'a search field over the marks to choose',
  'features/entries/ui/entries_search.dart': 'a search field',
  'features/entries/ui/entries_page.dart': 'a search field',
  'features/search/ui/search_page.dart': 'a search field',
  'app/settings_search.dart': 'a search field',
  'features/tags/ui/tags_page.dart': 'a search field',
  'app/demo/launch.dart': 'the preview start',
  'features/lock/ui/lock_screen.dart': 'the password, not an edit',
  'features/lock/ui/views/new_password_view.dart':
      'a password set before anything else; no way to leave it',
  'features/lock/ui/views/unlock_view.dart': 'the password, not an edit',
  'features/lock/ui/secret_panel.dart':
      'password panels with 取消; a secret is not kept to ask about',
  'packages/design/lib/dialogs.dart': 'askText: a dialog with 取消',
  'packages/design/lib/password_field.dart': 'a field of the lock screens',
  'packages/design/lib/code_field.dart': 'a field of the lock screens',
  'modules/rates/lib/src/feature/place_picker.dart':
      'places ticked, each kept as it is; and a search field',
  'modules/captures/lib/src/feature/lock_sheet.dart':
      'the password of the bills or the statements, not an edit',
  'core/widgets/pickers_days.dart': 'a picker; a choice closes it',
};
