import 'entry.dart';

/// The account 過往投資 is kept on: the buys and sales made before the
/// book began, or never written in it.
///
/// Their shares are held like any other, so they count in what is held
/// and in the net worth, while nothing was paid from any account of the
/// book: the account is built in, in no list, and never counted, and its
/// entries are in no month of the records (`EntryReader.inMonth`), so no
/// balance, no spending and no income moves with them.
const pastInvestmentsId = 'past-investments';

/// Whether an entry is one of 過往投資.
extension PastInvestment on Entry {
  bool get isPast => account == pastInvestmentsId;

  /// Whether the day it was bought is not known ([EntryMark.undated]).
  bool get isUndated => mark == EntryMark.undated;
}
