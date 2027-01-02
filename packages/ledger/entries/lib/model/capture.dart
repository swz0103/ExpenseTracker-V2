/// A purchase read from outside the book (自動帶入), waiting to be booked:
/// shared by the app's ledger, which keeps it, and the captures module,
/// which reads and shows it. Whether one may be kept is `captureIssues`.
library;

/// Where a [Capture] stands: waiting for the person, booked as an entry,
/// or left out by them. One that is done with stays on its shelf, so the
/// same purchase heard of again is not asked about twice.
enum CaptureState { waiting, booked, ignored }

/// One place a [Capture] was heard of: the kind of reader it came through
/// ([from], such as a bank's own notices) and the message ([id]), which
/// is the same however often it is read.
final class CaptureSource {
  const CaptureSource(this.id, this.from);

  final String id;
  final String from;

  @override
  bool operator ==(Object other) =>
      other is CaptureSource && other.id == id && other.from == from;

  @override
  int get hashCode => Object.hash(id, from);

  @override
  String toString() => 'CaptureSource($id, $from)';
}

/// The cards of the book by the last fours each is named by. A card has
/// more than one where a phone pays with it under a number of its own, so
/// its bank can name one purchase by one of them in a notice and by
/// another in a mail: digits are compared here, never as they are written.
final class CardDigits {
  const CardDigits(this._cards);

  /// The last fours of each card.
  final List<List<String>> _cards;

  /// Whether [a] and [b] name one card of the book, or are the same.
  bool one(String a, String b) =>
      a == b || _cards.any((c) => c.contains(a) && c.contains(b));

  /// Whether [a] and [b] can name one card: also when a message told of
  /// none, or of one the book does not know yet.
  bool mayBeOne(String? a, String? b) =>
      a == null || b == null || one(a, b) || !_known(a) || !_known(b);

  bool _known(String digits) => _cards.any((c) => c.contains(digits));
}

/// Money spent, as a message told of it: how much, when, where and on which
/// card, or, of an e-invoice, for what ([invoice]). Nothing of it is in the
/// book until it is booked.
///
/// A message that tells of a purchase in words no reader knows is one too,
/// with its own [text] and no [amount], for the person to read and book.
/// So is a trade in shares ([Capture.traded]): its figures are in [trade],
/// and to a version that knows none it is one of those.
final class Capture {
  const Capture({
    required this.id,
    required this.amount,
    required this.at,
    required this.merchant,
    required this.sources,
    this.lastFour,
    this.kind,
    this.invoice,
    this.text,
    this.unverified = false,
    this.state = CaptureState.waiting,
  }) : trade = null;

  /// A [trade] on the day [at], which is [text] in words. It has no
  /// [amount]: a version before would book one as spending.
  const Capture.traded({
    required this.id,
    required this.at,
    required CaptureTrade this.trade,
    required String this.text,
    required this.sources,
    this.unverified = false,
    this.state = CaptureState.waiting,
  }) : amount = 0,
       merchant = '',
       lastFour = null,
       kind = null,
       invoice = null;

  /// What it is known by for good: its first message's id.
  final String id;

  /// In the home currency; above nothing, unless it could not be read
  /// ([text]) or is a [trade].
  final int amount;

  /// The minute it was spent, as the clock on the wall said, kept in UTC
  /// as every day in the book is; of an e-invoice, which has only its day,
  /// that day.
  final DateTime at;

  /// The shop as the message names it; empty when it names none.
  final String merchant;

  /// The last four digits of the card; null when the message has none.
  final String? lastFour;

  /// What the message says the money went on, such as 餐飲: the bank's word,
  /// told where it does not name the shop; null when it says none.
  final String? kind;

  /// Of an e-invoice, the note its entry takes: what was bought and its
  /// number, as one scanned or imported has. Null for what a card's bank
  /// tells of; an invoice in turn never says what paid it.
  final String? invoice;

  /// The message itself, when it could not be read, or its [trade] in
  /// words; null for one that was.
  final String? text;

  /// The shares bought or sold, when it is that; null for a purchase.
  final CaptureTrade? trade;

  /// Whether nothing that told of it was found to be from who it says it
  /// is, such as a mail anyone could have written: it waits for the person
  /// whatever it says, and is told apart (未驗證).
  final bool unverified;

  /// Every message that told of it, the first heard first; never empty.
  final List<CaptureSource> sources;

  final CaptureState state;

  /// The id of the entry it is booked as: always the same one, so it is
  /// never booked twice.
  String get entryId => '$entryPrefix$id';

  /// What the id of an entry booked from a capture starts with.
  static const entryPrefix = 'capture-';

  /// How far apart two messages of one purchase can be.
  static const window = Duration(minutes: 10);

  /// Whether [other] tells of the same purchase from somewhere else: the
  /// same amount on one of the [cards] within [window], from no reader
  /// this one was heard through ([sharesReader]). With no card to go by
  /// they are not told to be one.
  bool sameAs(Capture other, CardDigits cards) =>
      switch ((lastFour, other.lastFour)) {
        (final mine?, final its?) => cards.one(mine, its),
        _ => false,
      } &&
      amount == other.amount &&
      at.difference(other.at).abs() <= window &&
      !sharesReader(other);

  /// Whether one reader told of both this and [other]: two alike through
  /// one are two purchases, such as two bus rides.
  bool sharesReader(Capture other) =>
      sources.any((s) => other.sources.any((o) => o.from == s.from));

  /// This capture as [other] tells of it too ([sameAs]): heard of from
  /// both, with the shop and the kind it did not know taken from there; one
  /// of them verified, it is.
  Capture heardAs(Capture other) => _with(
    merchant: merchant.isEmpty ? other.merchant : merchant,
    kind: kind ?? other.kind,
    sources: List.unmodifiable({...sources, ...other.sources}),
    unverified: unverified && other.unverified,
  );

  /// This capture as one told of by what may not be from who it says.
  Capture asUnverified() => _with(unverified: true);

  /// This capture in [state].
  Capture inState(CaptureState state) => _with(state: state);

  Capture _with({
    String? merchant,
    String? kind,
    List<CaptureSource>? sources,
    bool? unverified,
    CaptureState? state,
  }) => switch (trade) {
    final trade? => Capture.traded(
      id: id,
      at: at,
      trade: trade,
      text: text!,
      unverified: unverified ?? this.unverified,
      sources: sources ?? this.sources,
      state: state ?? this.state,
    ),
    null => Capture(
      id: id,
      amount: amount,
      at: at,
      merchant: merchant ?? this.merchant,
      lastFour: lastFour,
      kind: kind ?? this.kind,
      invoice: invoice,
      text: text,
      unverified: unverified ?? this.unverified,
      sources: sources ?? this.sources,
      state: state ?? this.state,
    ),
  };
}

/// Shares bought, or sold, as a broker's statement has it, in the home
/// currency.
final class CaptureTrade {
  const CaptureTrade({
    required this.sell,
    required this.name,
    required this.shares,
    required this.amount,
    this.code,
    this.price,
    this.fee = 0,
    this.tax = 0,
    this.dayTrade = false,
    this.agrees = true,
    this.settles,
  });

  final bool sell;

  /// The stock as the statement calls it; empty when by its code alone.
  final String name;

  /// Its code, when the statement says it.
  final String? code;
  final int shares;

  /// The price of one, as the statement writes it; null when it does not.
  /// Not to be worked out from [amount], which is cut to the dollar.
  final double? price;

  /// What the shares came to, before the fee and the tax.
  final int amount;
  final int fee;
  final int tax;

  /// A sale closing a position of the same day.
  final bool dayTrade;

  /// Whether the statement's own figures say the same.
  final bool agrees;

  /// The day the statement says it is paid on, as a UTC midnight; null
  /// when it does not say. Shown only: an entry is dated on the trade's.
  final DateTime? settles;

  /// What is paid for it in the end, or got for a sale.
  int get paid => sell ? amount - fee - tax : amount + fee;

  /// What tells two trades of one day to be the same, as where two
  /// messages have it.
  Object get key => (sell, code ?? name, shares, amount, fee, tax);
}
