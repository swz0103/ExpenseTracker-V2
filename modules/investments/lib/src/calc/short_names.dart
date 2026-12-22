import 'package:domain/investments.dart' show Holding;

import '../model/words.dart';

/// The names [holdings] go by on 投資's cards, half a page wide, by code:
/// what the person called it ([kept]), else the name without its issuer
/// when that is long ([shortNameOf]). Two that would then read alike, as
/// two issuers' 美債20年, keep their whole names; one with no name goes
/// by its code.
Map<String, String> shortNames(
  Iterable<Holding> holdings, {
  required bool Function(String code) isEtf,
  required String? Function(String code) kept,
}) {
  final whole = {
    for (final h in holdings) h.code: h.name.isEmpty ? h.code : h.name,
  };
  final short = {
    for (final MapEntry(key: code, value: name) in whole.entries)
      code: isEtf(code) ? shortNameOf(name) : name,
  };
  final times = <String, int>{};
  for (final name in short.values) {
    times[name] = (times[name] ?? 0) + 1;
  }
  return {
    for (final MapEntry(key: code, value: name) in short.entries)
      code: kept(code) ?? (times[name] == 1 ? name : whole[code]!),
  };
}

/// An ETF's [name] as people say it: 元大台灣50 is 台灣50, 群益台灣精選高息
/// is 精選高息. One of five characters or fewer, such as 富邦台50, stays
/// whole; a longer one drops its issuer, and then 台灣 when four or more
/// are left after it.
String shortNameOf(String name) {
  if (name.length <= _longest) return name;
  final issuer = ListWords.issuers.where(name.startsWith).firstOrNull;
  if (issuer == null) return name;
  final rest = name.substring(issuer.length);
  // Too little left to know it by.
  if (rest.length < 3) return name;
  for (final country in ListWords.taiwan) {
    if (rest.startsWith(country) && rest.length - country.length >= 4) {
      return rest.substring(country.length);
    }
  }
  return rest;
}

/// The longest name a card half a page wide shows beside its code.
const _longest = 5;

/// The most characters a name the person gives may have: what a card half
/// a page wide keeps on one line.
const longestGivenName = 12;
