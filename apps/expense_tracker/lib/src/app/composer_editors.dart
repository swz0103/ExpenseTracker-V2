import '../features/accounts/forms/account_editor.dart' show ensureAccount;
import '../features/categories/forms/category_editor.dart'
    show showCategoryEditor;
import '../features/entries/forms/composer.dart';

/// What 記一筆 opens of the accounts and the categories, put together
/// here so that entries imports neither (rule A2, review 138 R138-4).
const composerEditors = ComposerEditors(
  ensureAccount: ensureAccount,
  categoryEditor: showCategoryEditor,
);
