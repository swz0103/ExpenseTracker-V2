import 'package:core/money/typed_text.dart' show searchKey;

/// Those of [names] that hold [query], in their order: read as 設定's and
/// 紀錄's searches read it ([searchKey]: 臺 as 台, full-width as half, any
/// case, spaces left out). None for a blank query.
///
/// [tags]: a # typed before a tag is how it is shown, not its name, so it
/// is left out; a merchant's is its own (「#1 咖啡」, R97-6).
List<String> namesHolding(
  String query,
  List<String> names, {
  bool tags = false,
}) {
  var key = searchKey(query);
  if (tags && key.startsWith('#')) key = key.substring(1);
  if (key.isEmpty) return const [];
  return [
    for (final name in names)
      if (searchKey(name).contains(key)) name,
  ];
}
