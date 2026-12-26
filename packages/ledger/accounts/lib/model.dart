/// What an account is (D142): the record the app keeps for each account,
/// shared with the modules; and a category, with a new book's starters
/// (D143: the import module adds both); and a loan's terms, kept by
/// account id, never on the account, with what the book says of the loan
/// (review 86, R86-4).
library;

export 'model/account.dart';
export 'model/account_order.dart';
export 'model/category.dart';
export 'model/loan_terms.dart';
