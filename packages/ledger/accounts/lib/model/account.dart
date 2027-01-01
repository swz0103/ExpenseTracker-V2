import 'package:domain/credit_cards.dart' show CardScheduleChange;
import 'package:ledger_entries/model.dart' show AccountKind, homeCode;

/// A field of an [Account] that may be empty, to empty with
/// [Account.copyWith]'s `cleared`: a card's limit taken off, an icon put
/// back to its kind's.
enum AccountOptional {
  icon,
  closingDay,
  dueDay,
  limit,
  principal,
  place,
  color,
  brokerDiscount,
  lastFour,
  unbilledOpening,
}

/// What is kept of a card's number ([Account.fours]): four digits.
abstract final class LastFour {
  static const length = 4;

  static final _digits = RegExp(r'^[0-9]{4}$');

  /// Whether [text] is four digits and nothing else.
  static bool holds(String text) => _digits.hasMatch(text);

  /// The digits [typed], spaces around them aside; null when they are not
  /// four.
  static String? read(String typed) =>
      holds(typed.trim()) ? typed.trim() : null;

  /// What stands between two of a card's fours.
  static const between = '、';

  /// Every four of [typed], told apart by [between], a comma or a space,
  /// each once; null when one of them is not four digits.
  static List<String>? readAll(String typed) {
    final parts = typed.split(_between).where((part) => part.isNotEmpty);
    return parts.every(holds)
        ? [
            ...{...parts},
          ]
        : null;
  }

  static final _between = RegExp(r'[、,，\s]+');
}

final class Account {
  const Account(
    this.id,
    this.name,
    this.kind,
    this.opening, {
    this.icon,
    this.closingDay,
    this.dueDay,
    this.limit,
    this.archived = false,
    this.inNetWorth = true,
    this.currency = homeCode,
    this.closes = const {},
    this.history = const [],
    this.principal,
    this.place,
    this.color,
    this.brokerDiscount,
    this.lastFour,
    this.moreFours = const [],
    this.unbilledOpening,
  });

  final String id;

  /// The colour picked for the account, as ARGB; null takes its [kind]'s.
  final int? color;

  /// The broker's discount on the fee of a trade paid from or into this
  /// account, in basis points of the full fee (6000 for 6折), within
  /// `BrokerDiscountRange`; null takes the phone-wide preference 券商手續費
  /// 折扣.
  final int? brokerDiscount;

  /// The last four digits of a card's number as printed (0012 with its
  /// noughts), by which a bank's notice of a payment names the card; null
  /// when not given, else as [LastFour.holds]. No more of the number is
  /// ever kept.
  final String? lastFour;

  /// The other last fours the card is named by, each as [lastFour]: a
  /// phone pays under a number of its own, and so does a card added to
  /// this one (附卡). Kept beside [lastFour], which an older version reads.
  final List<String> moreFours;

  /// Every last four the card is named by.
  List<String> get fours => [?lastFour, ...moreFours];
  final String name;
  final AccountKind kind;

  /// A loan's amount when it was taken out, so what is paid of it shows;
  /// null when not given.
  final int? principal;

  /// Where the account stands on 帳戶, in the order set there; null
  /// for one never placed, which follows the placed ones by kind.
  final int? place;

  /// What the account is kept in, such as TWD or USD. Its [opening], its
  /// entries and its balance count the smallest unit of it: whole NT$,
  /// US cents.
  final String currency;

  /// Kept in a currency other than NT$.
  bool get foreign => currency != homeCode;

  /// A card's statements that close on another day than scheduled, such
  /// as around a holiday: the actual close by the scheduled one.
  final Map<DateTime, DateTime> closes;

  /// A card's earlier billing days, oldest first, so statements closed
  /// before a change keep their dates.
  final List<CardScheduleChange> history;

  /// The account's own mark, such as 'safe' or 'chat'; null takes the
  /// mark of its [kind].
  final String? icon;

  /// The balance before the first entry; negative for card debt.
  final int opening;

  /// The part of a card's [opening] debt no statement had billed when it
  /// was typed, and the day it was typed: on the statement that day falls
  /// in, as a purchase of that day is. Null when all of it had been
  /// billed, as in a book kept before this was asked. Read through
  /// [openedAfter].
  final ({int owed, DateTime on})? unbilledOpening;

  /// What of the [opening] debt is on no statement closed by the end of
  /// [close]: [unbilledOpening] while its day is after it, never more than
  /// the debt there is.
  int openedAfter(DateTime close) => switch (unbilledOpening) {
    (:final owed, :final on) when on.isAfter(close) && opening < 0 =>
      owed.clamp(0, -opening),
    _ => 0,
  };

  /// A card's statement closing day and payment day of the month, and
  /// its credit limit.
  final int? closingDay;
  final int? dueDay;
  final int? limit;

  /// Closed and kept only for its history: left out of lists and pickers.
  final bool archived;

  /// Counted in the totals and net worth.
  final bool inNetWorth;

  /// This account with each field given in place of its own; a field
  /// left out (or given null) is kept. A field named in [cleared] is
  /// emptied, whatever is given for it.
  Account copyWith({
    String? name,
    AccountKind? kind,
    int? opening,
    String? icon,
    int? closingDay,
    int? dueDay,
    int? limit,
    bool? archived,
    bool? inNetWorth,
    Map<DateTime, DateTime>? closes,
    List<CardScheduleChange>? history,
    int? principal,
    int? place,
    int? color,
    int? brokerDiscount,
    String? lastFour,
    List<String>? moreFours,
    ({int owed, DateTime on})? unbilledOpening,
    Set<AccountOptional> cleared = const {},
  }) {
    T? or<T>(AccountOptional field, T? given, T? own) =>
        cleared.contains(field) ? null : given ?? own;
    return Account(
      id,
      name ?? this.name,
      kind ?? this.kind,
      opening ?? this.opening,
      icon: or(AccountOptional.icon, icon, this.icon),
      closingDay: or(AccountOptional.closingDay, closingDay, this.closingDay),
      dueDay: or(AccountOptional.dueDay, dueDay, this.dueDay),
      limit: or(AccountOptional.limit, limit, this.limit),
      archived: archived ?? this.archived,
      inNetWorth: inNetWorth ?? this.inNetWorth,
      currency: currency,
      closes: closes ?? this.closes,
      history: history ?? this.history,
      principal: or(AccountOptional.principal, principal, this.principal),
      place: or(AccountOptional.place, place, this.place),
      color: or(AccountOptional.color, color, this.color),
      brokerDiscount: or(
        AccountOptional.brokerDiscount,
        brokerDiscount,
        this.brokerDiscount,
      ),
      lastFour: or(AccountOptional.lastFour, lastFour, this.lastFour),
      moreFours: moreFours ?? this.moreFours,
      unbilledOpening: or(
        AccountOptional.unbilledOpening,
        unbilledOpening,
        this.unbilledOpening,
      ),
    );
  }

  /// This account named by [fours], and by none it had besides.
  Account withFours(List<String> fours) => copyWith(
    lastFour: fours.firstOrNull,
    moreFours: [...fours.skip(1)],
    cleared: {if (fours.isEmpty) AccountOptional.lastFour},
  );
}
