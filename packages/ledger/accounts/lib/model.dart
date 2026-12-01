/// What an account is (D142): the record the app keeps for each account,
/// shared with the modules; and a category, with a new book's starters
/// (D143: the import module adds both). A loan's terms are kept by the loans module,
/// by account id, never on the account.
library;

export 'model/account.dart';
export 'model/category.dart';
