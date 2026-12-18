/// Whether [name] is one the app keeps a receipt photo under: letters,
/// digits, `_`, `.` and `-`, and not only dots, so it always names a file
/// inside the receipts folder ("." and ".." name a folder).
///
/// A backup's photos and the book's receipt rows are both checked with
/// it, so a restore skips such a name instead of failing on it.
bool isReceiptName(String name) => _receiptName.hasMatch(name);

final _receiptName = RegExp(r'^(?!\.+$)[\w.-]+$');
