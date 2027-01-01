import 'dart:io';
import 'dart:typed_data';

/// A chosen file larger than the most its caller takes ([maxBytes]): the
/// phone did not copy it in, so nothing of it is read.
final class PickedFileTooLarge implements Exception {
  const PickedFileTooLarge(this.maxBytes);

  /// The most bytes the caller takes.
  final int maxBytes;

  @override
  String toString() => 'PickedFileTooLarge($maxBytes)';
}

/// A chosen file as the phone copied it in: what it is called, and where
/// the copy is, which its reader deletes.
typedef PickedCopy = ({String name, String path});

/// A chosen file read: what it is called, and what it holds.
typedef PickedBytes = ({String name, Uint8List bytes});

/// What each of [copies] is called and holds; the copies are deleted,
/// also when one cannot be read.
Future<List<PickedBytes>> takeCopies(List<PickedCopy> copies) async {
  try {
    return [
      for (final (:name, :path) in copies)
        (name: name, bytes: await File(path).readAsBytes()),
    ];
  } finally {
    for (final (name: _, :path) in copies) {
      final copy = File(path);
      if (copy.existsSync()) await copy.delete();
    }
  }
}
