/// A chosen file larger than the most its caller takes ([maxBytes]): the
/// phone did not copy it in, so nothing of it is read (review 60).
final class PickedFileTooLarge implements Exception {
  const PickedFileTooLarge(this.maxBytes);

  /// The most bytes the caller takes.
  final int maxBytes;

  @override
  String toString() => 'PickedFileTooLarge($maxBytes)';
}
