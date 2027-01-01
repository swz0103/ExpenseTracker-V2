import 'dart:typed_data';

/// AES (FIPS 197) in blocks that follow one another (CBC), with a key of
/// 16 or 32 bytes: what PDFs are locked with since 1.6. Only to open what
/// someone else locked, and for the sums a password is checked by; the app
/// locks nothing with it.
final class Aes {
  Aes(List<int> key) : _round = _roundKeys(key);

  static const block = 16;

  /// The key of every round, one after another.
  final Uint8List _round;

  int get _rounds => _round.length ~/ block - 1;

  /// [bytes], whole blocks, locked after [from].
  Uint8List lock(Uint8List bytes, List<int> from) {
    final out = Uint8List.fromList(bytes);
    for (var at = 0; at < out.length; at += block) {
      for (var i = 0; i < block; i++) {
        out[at + i] ^= at == 0 ? from[i] : out[at - block + i];
      }
      _lockBlock(Uint8List.sublistView(out, at, at + block));
    }
    return out;
  }

  /// [bytes], whole blocks, opened after [from].
  Uint8List open(Uint8List bytes, List<int> from) {
    final out = Uint8List.fromList(bytes);
    for (var at = 0; at < out.length; at += block) {
      _openBlock(Uint8List.sublistView(out, at, at + block));
      for (var i = 0; i < block; i++) {
        out[at + i] ^= at == 0 ? from[i] : bytes[at - block + i];
      }
    }
    return out;
  }

  void _lockBlock(Uint8List state) {
    _add(state, 0);
    for (var round = 1; round <= _rounds; round++) {
      for (var i = 0; i < block; i++) {
        state[i] = _box[state[i]];
      }
      _turn(state, 1);
      if (round < _rounds) _mix(state, 2, 3, 1, 1);
      _add(state, round);
    }
  }

  void _openBlock(Uint8List state) {
    for (var round = _rounds; round > 0; round--) {
      _add(state, round);
      if (round < _rounds) _mix(state, 14, 11, 13, 9);
      _turn(state, -1);
      for (var i = 0; i < block; i++) {
        state[i] = _unbox[state[i]];
      }
    }
    _add(state, 0);
  }

  void _add(Uint8List state, int round) {
    for (var i = 0; i < block; i++) {
      state[i] ^= _round[round * block + i];
    }
  }

  /// Turns each row of [state], kept column by column, by its own number.
  static void _turn(Uint8List state, int way) {
    final was = Uint8List.fromList(state);
    for (var row = 1; row < 4; row++) {
      for (var column = 0; column < 4; column++) {
        state[column * 4 + row] = was[(column + way * row) % 4 * 4 + row];
      }
    }
  }

  static void _mix(Uint8List state, int a, int b, int c, int d) {
    for (var at = 0; at < block; at += 4) {
      final [w, x, y, z] = state.sublist(at, at + 4);
      state[at] = _times(w, a) ^ _times(x, b) ^ _times(y, c) ^ _times(z, d);
      state[at + 1] = _times(w, d) ^ _times(x, a) ^ _times(y, b) ^ _times(z, c);
      state[at + 2] = _times(w, c) ^ _times(x, d) ^ _times(y, a) ^ _times(z, b);
      state[at + 3] = _times(w, b) ^ _times(x, c) ^ _times(y, d) ^ _times(z, a);
    }
  }

  /// [byte] times [by] as AES multiplies.
  static int _times(int byte, int by) {
    var product = 0;
    for (var left = by, doubled = byte; left > 0; left >>= 1) {
      if (left.isOdd) product ^= doubled;
      doubled = doubled << 1 ^ (doubled > 0x7f ? 0x11b : 0);
    }
    return product;
  }

  static Uint8List _roundKeys(List<int> key) {
    if (key.length != 16 && key.length != 32) {
      throw ArgumentError.value(key.length, 'key', 'Not an AES key');
    }
    final words = key.length ~/ 4;
    final out = Uint8List(block * (words + 7));
    out.setAll(0, key);
    var constant = 1;
    for (var at = key.length; at < out.length; at += 4) {
      var last = out.sublist(at - 4, at);
      final word = at ~/ 4;
      if (word % words == 0) {
        final [a, b, c, d] = last;
        last = Uint8List.fromList([
          _box[b] ^ constant,
          _box[c],
          _box[d],
          _box[a],
        ]);
        constant = _times(constant, 2);
      } else if (words > 6 && word % words == 4) {
        last = Uint8List.fromList([for (final byte in last) _box[byte]]);
      }
      for (var i = 0; i < 4; i++) {
        out[at + i] = out[at - key.length + i] ^ last[i];
      }
    }
    return out;
  }

  /// What each byte is swapped for, worked out as the standard defines it:
  /// its inverse, turned and added.
  static final Uint8List _box = () {
    final box = Uint8List(256);
    int turned(int byte, int by) => (byte << by | byte >> (8 - by)) & 0xff;
    // Three makes every byte but nought, its inverse the same way back.
    for (var made = 1, inverse = 1, i = 0; i < 255; i++) {
      box[made] =
          inverse ^
          turned(inverse, 1) ^
          turned(inverse, 2) ^
          turned(inverse, 3) ^
          turned(inverse, 4) ^
          0x63;
      made = _times(made, 3);
      inverse = _times(inverse, 0xf6);
    }
    box[0] = 0x63;
    return box;
  }();

  static final Uint8List _unbox = () {
    final back = Uint8List(256);
    for (var i = 0; i < 256; i++) {
      back[_box[i]] = i;
    }
    return back;
  }();
}
