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
  }

  /// Brings the phone's old preference [phone] into a book that keeps no
  /// broker terms yet, the first time it is opened with this version; a
  /// book with its own keeps them. Whether it was brought over.
  bool adoptFromPhone(BrokerSettings? phone) {
    if (phone == null || _settings.brokerKept) return false;
    _settings.setBroker(phone);
    _context.keep(WriteBatch(broker: phone));
    _context.signal();
    return true;
  }
}
