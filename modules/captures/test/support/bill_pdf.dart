import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show md5;
import 'package:ledger_captures/src/calc/pdf/pdf_lock.dart';

/// Words drawn on a page: where they begin, over the page's left and foot,
/// and how wide they are.
typedef Drawn = (double left, double y, String words, double width);

/// A PDF laid out as 國泰世華's bills are, [pages] of words, locked with
/// [password] unless there is none: PDF 1.4, a font whose codes a map says
/// the letters of, and a barcode's font with none.
///
/// [drawnBy] draws the pages by its own operators instead, from the codes
/// of some words; [listed] tells all the letters as one range's list.
Uint8List billPdf(
  List<List<Drawn>> pages, {
  String? password = 'A123456789',
  String filter = '/FlateDecode',
  String Function(String Function(String words) codes)? drawnBy,
  bool listed = false,
}) {
  final letters = {
    for (final page in pages)
      for (final (_, _, words, _) in page) ...words.split(''),
  }.toList();
  int code(String letter) => letters.indexOf(letter) + 1;
  String hex(String words) => [
    for (final letter in words.split(''))
      code(letter).toRadixString(16).padLeft(4, '0'),
  ].join();
  // Every letter is 8.5 high and as wide as its words make it.
  String drawn(List<Drawn> page) => [
    'q 0.5 0 0 0.5 0 0 cm BT',
    for (final (left, y, words, width) in page) ...[
      '/F 17 Tf 1 0 0 1 ${left * 2} ${y * 2} Tm',
      '${(width / words.length / 8.5 * 1000 - 1000) / 1000 * 17} Tc',
      '[<${hex(words[0])}> 0 <${hex(words.substring(1))}>] TJ',
    ],
    '/B 17 Tf 1 0 0 1 20 20 Tm <00010002> Tj ET Q',
  ].join('\n');

  final map = [
    '1 begincodespacerange <0000> <ffff> endcodespacerange',
    if (listed)
      '1 beginbfrange <0001> <${hex(letters.last)}> '
          '[${[for (final letter in letters) '<${_utf16(letter)}>'].join(' ')}]'
          ' endbfrange',
    '1 beginbfrange <0001> <0001> <${_utf16(letters.first)}> endbfrange',
    '${letters.length - 1} beginbfchar',
    for (final letter in letters.skip(1))
      '<${hex(letter)}> <${_utf16(letter)}>',
    'endbfchar',
  ].join('\n');

  final file = _Written(password, filter);
  final kids = [for (var i = 0; i < pages.length; i++) '${7 + 2 * i} 0 R'];
  file
    ..add('<< /Type /Catalog /Pages 2 0 R >>')
    ..add(
      '<< /Type /Pages /Count ${pages.length} /Kids [${kids.join(' ')}] '
      '/Resources << /Font << /F 3 0 R /B 6 0 R >> >> >>',
    )
    ..add(
      '<< /Type /Font /Subtype /Type0 /ToUnicode 4 0 R '
      '/DescendantFonts [5 0 R] >>',
    )
    ..stream(map)
    ..add('<< /Type /Font /DW 1000 /W [1 [1000] 2 3 1000] >>')
    ..add('<< /Type /Font /Subtype /Type0 /DescendantFonts [5 0 R] >>');
  for (var i = 0; i < pages.length; i++) {
    file
      ..add('<< /Type /Page /Parent 2 0 R /Contents ${8 + 2 * i} 0 R >>')
      ..stream(drawnBy?.call(hex) ?? drawn(pages[i]));
  }
  return file.end();
}

String _utf16(String letter) =>
    letter.codeUnitAt(0).toRadixString(16).padLeft(4, '0');

/// The objects of a PDF one by one, their streams locked.
final class _Written {
  _Written(this._password, this._filter);

  final String? _password;
  final String _filter;
  final _bytes = BytesBuilder()..add(latin1.encode('%PDF-1.4\n'));
  final _places = <int>[];

  static final _id = List.filled(16, 7);
  static final _owner = List.filled(32, 9);
  static const _leave = -4;

  late final _key = _password == null ? null : _keyOf(_password);

  /// The key [password] makes, worked out here on its own.
  static List<int> _keyOf(String password) => md5
      .convert([
        ...latin1.encode(password),
        ...padding.take(32 - password.length),
        ..._owner,
        for (final shift in [0, 8, 16, 24]) (_leave >> shift) & 0xff,
        ..._id,
      ])
      .bytes
      .sublist(0, 5);

  static const padding = [
    0x28, 0xbf, 0x4e, 0x5e, 0x4e, 0x75, 0x8a, 0x41, //
    0x64, 0x00, 0x4e, 0x56, 0xff, 0xfa, 0x01, 0x08,
    0x2e, 0x2e, 0x00, 0xb6, 0xd0, 0x68, 0x3e, 0x80,
    0x2f, 0x0c, 0xa9, 0xfe, 0x64, 0x53, 0x69, 0x7a,
  ];

  void add(String about) => _object(latin1.encode(about));

  void stream(String words) {
    var held = Uint8List.fromList(zlib.encode(latin1.encode(words)));
    if (_key case final key?) {
      final number = _places.length + 1;
      held = rc4(
        md5.convert([...key, number, 0, 0, 0, 0]).bytes.sublist(0, 10),
        held,
      );
    }
    _object([
      ...latin1.encode(
        '<< /Filter $_filter /Length ${held.length} >> stream\r\n',
      ),
      ...held,
      ...latin1.encode('\r\nendstream'),
    ]);
  }

  void _object(List<int> body) {
    _places.add(_bytes.length);
    _bytes
      ..add(latin1.encode('${_places.length} 0 obj\n'))
      ..add(body)
      ..add(latin1.encode('\nendobj\n'));
  }

  static String _hex(List<int> bytes) =>
      '<${[for (final b in bytes) b.toRadixString(16).padLeft(2, '0')].join()}>';

  Uint8List end() {
    if (_key case final key?) {
      final check = rc4(key, Uint8List.fromList(padding));
      add(
        '<< /Filter /Standard /V 1 /R 2 /P $_leave '
        '/O ${_hex(_owner)} /U ${_hex(check)} >>',
      );
    }
    final table = _bytes.length;
    _bytes.add(
      latin1.encode(
        [
          'xref',
          '0 ${_places.length + 1}',
          '0000000000 65535 f ',
          for (final place in _places) '${'$place'.padLeft(10, '0')} 00000 n ',
          'trailer << /Root 1 0 R /Size ${_places.length + 1}',
          if (_key != null)
            '/Encrypt ${_places.length} 0 R /ID [${_hex(_id)} ${_hex(_id)}]',
          '>>',
          'startxref',
          '$table',
          '%%EOF',
        ].join('\n'),
      ),
    );
    return _bytes.takeBytes();
  }
}

/// A line of a made-up bill: `amount` as it is written, the rest as the
/// columns have them.
typedef BillRow = ({
  String day,
  String posted,
  String what,
  String amount,
  String card,
  String country,
  String currency,
});

BillRow billRow(
  String day,
  String what,
  String amount, {
  String? posted,
  String card = '1234',
  String country = 'TW',
  String currency = 'TWD',
}) => (
  day: day,
  posted: posted ?? day,
  what: what,
  amount: amount,
  card: card,
  country: country,
  currency: currency,
);

/// A row of what the bank itself charges: with no country.
BillRow feeRow(String day, String what, String amount) =>
    billRow(day, what, amount, country: '', currency: '');

/// The pages of a bill as 國泰世華 lays it out: [rows] (and [more] on the
/// page after), after what was owed [before] and [paid]; [total], and what
/// is paid in instalments, each `(day, what, whole)`.
List<List<Drawn>> billPages(
  List<BillRow> rows, {
  List<BillRow> more = const [],
  String before = '1,000',
  String paid = '-1,000',
  required String total,
  List<(String, String, String)> plans = const [],
}) => [
  [(222, 768.2, '115/12/07', 52), (232, 968.2, '信用卡帳單', 55)],
  [
    ..._heads(860),
    ..._sum(843, '上期帳單總額', before),
    ..._row(
      831,
      billRow('11/23', '本行自動扣繳', paid, card: '', country: '', currency: ''),
    ),
    ..._sum(821, '繳款小計', paid),
    for (final (i, row) in rows.indexed) ..._row(797 - 12.0 * i, row),
    (280, 21.5, '-----接次頁-----', 56),
  ],
  [
    ..._heads(909),
    for (final (i, row) in more.indexed) ..._row(892 - 12.0 * i, row),
    ..._sum(667, '正卡本期消費', total),
    ..._sum(643, '本期應繳總額', total),
    (30, 629, '本行保留變更或終止本服務之權利', 200),
    (69, 450, '消費日', 27),
    (167, 450, '分期交易摘要', 54),
    (291, 450, '分期總金額', 45),
    for (final (i, (day, what, whole)) in plans.indexed) ...[
      (63, 437 - 12.0 * i, day, 39),
      (115, 437 - 12.0 * i, what, 106),
      (308, 437 - 12.0 * i, '         $whole', 44),
      (535, 437 - 12.0 * i, '1234', 20),
    ],
  ],
];

List<Drawn> _heads(double y) => [
  (342, y + 4.5, '卡號', 17),
  (372, y + 4.5, '行動卡號', 34),
  (415, y + 4.5, '消費', 17),
  (38, y, '消費日', 25),
  (119, y, '交易說明', 34),
  (289, y, '新臺幣金額', 42),
  (447, y, '幣別', 17),
  (508, y, '外幣金額', 34),
  (551, y, '折算日', 26),
  (82, y - 4.6, '起息日', 26),
  (338, y - 4.6, '後四碼', 25),
  (376, y - 4.6, '後四碼', 26),
  (415, y - 4.6, '國家', 17),
];

List<Drawn> _sum(double y, String what, String amount) => [
  (119, y, what, 51),
  _amount(y, amount),
];

/// An amount ends where its column does.
Drawn _amount(double y, String amount) =>
    (331 - 4.5 * amount.length, y, amount, 4.5 * amount.length);

List<Drawn> _row(double y, BillRow row) => [
  (40, y, row.day, 21),
  (84, y, row.posted, 21),
  (119, y, row.what, 8.5 * row.what.length),
  _amount(y, row.amount),
  if (row.card.isNotEmpty) (341, y, row.card, 19),
  if (row.country.isNotEmpty) (418, y, row.country, 12),
  if (row.currency.isNotEmpty) (446, y, row.currency, 19),
];
