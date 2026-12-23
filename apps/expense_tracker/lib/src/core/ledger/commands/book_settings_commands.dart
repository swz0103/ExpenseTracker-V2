import '../models/auto_fix.dart';
import '../models/broker_settings.dart';
import '../persistence/write_batch.dart';
import '../repositories/book_settings_repository.dart';
import 'command_context.dart';

/// Changes the settings the book keeps (D146).
final class BookSettingsCommands {
  BookSettingsCommands({
    required this._context,
    required BookSettingsRepository repository,
  }) : _settings = repository;

  final CommandContext _context;
  final BookSettingsRepository _settings;

  /// Keeps [broker] as the book's broker terms. Nothing worked out rests
  /// on them, so the screens are only told.
  void setBroker(BrokerSettings broker) {
    if (!_settings.setBroker(broker)) return;
    _context.keep(WriteBatch(broker: broker));
    _context.signal();
    _settings.tell();
  }

  /// Calls the stock [code] by [name] on 投資 from now on; null for the
  /// name it comes with. Only 投資 shows them, and hears of it by
  /// `BookSettingsReader.changes`.
  void nameStock(String code, String? name) {
    if (!_settings.nameStock(code, name)) return;
    _context.keep(WriteBatch(stockNames: _settings.stockNames));
    _settings.tell();
  }

  /// Keeps [fixes] of the book step seen: the person said 看過了 of them
  /// on 待檢查紀錄 (D161). Nothing worked out rests on whether a fix is
  /// seen but 待檢查紀錄's list, which is kept against the fixes, so the
  /// screens are only told.
  void markSeen(Iterable<AutoFix> fixes) {
    final marked = _settings.markSeen(fixes);
    if (marked.isEmpty) return;
    _context.keep(WriteBatch(seenFixes: marked));
    _context.signal();
    _settings.tell();
  }

  /// Brings the broker terms kept on the phone, [phone], into the book:
  /// into a book that keeps none, as when first opened with this version
  /// or restored from a backup made before D146; or over the book's own
  /// when [changedElsewhere], that is an older app changed the phone's
  /// copy after the book's was last put there (FIX-R53: the newer change
  /// wins). Otherwise the book's own terms win. Whether they were brought
  /// over; safe to ask after every load and restore.
  bool adoptFromPhone(BrokerSettings? phone, {bool changedElsewhere = false}) {
    if (phone == null) return false;
    if (_settings.brokerKept && !changedElsewhere) return false;
    if (!_settings.setBroker(phone)) return false;
    _context.keep(WriteBatch(broker: phone));
    _context.signal();
    _settings.tell();
    return true;
  }
}
