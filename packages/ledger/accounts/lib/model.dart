/// What an account is: the record the app keeps for each account,
/// shared with the modules; and a category, with a new book's starters
/// (the import module adds both); and a loan's terms, kept by
/// account id, never on the account, with what the book says of the loan.
library;

export 'model/account.dart';
export 'model/account_order.dart';
export 'model/category.dart';
export 'model/loan_terms.dart';
