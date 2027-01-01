import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

/// The most a packed part of a file may hold: a page's words are a
/// thousandth of it. One made to fill the phone's memory is refused.
const mostUnpacked = 16 * 1024 * 1024;

/// What [packed], a part of a PDF, holds (zlib). Throws a
/// [FormatException] past [mostUnpacked] or for bytes that were not packed
/// so.
List<int> unpacked(List<int> packed) {
  final out = BytesBuilder(copy: false);
  final into = ZLibDecoder().startChunkedConversion(_UpTo(out, mostUnpacked));
  const step = 16 * 1024;
  for (var at = 0; at < packed.length; at += step) {
    into.add(packed.sublist(at, min(at + step, packed.length)));
  }
  into.close();
  return out.takeBytes();
}

/// Gathers bytes in [_out], [_most] at most.
final class _UpTo extends ByteConversionSinkBase {
  _UpTo(this._out, this._most);

  final BytesBuilder _out;
  final int _most;

  @override
  void add(List<int> chunk) {
    if (_out.length + chunk.length > _most) {
      throw const FormatException('A file that unpacks to too much.');
    }
    _out.add(chunk);
  }

  @override
  void close() {}
}
