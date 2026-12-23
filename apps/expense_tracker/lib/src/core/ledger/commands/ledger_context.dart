import 'package:flutter/foundation.dart' show ValueNotifier;

import '../cache/topic.dart';
import '../persistence/write_batch.dart';
import '../models/models.dart' show TrashStamp;
import 'command_context.dart';
import 'command_exceptions.dart';

/// The ledger as its commands see it: what [CommandContext] asks for, each
/// handed over by the ledger, which keeps the rest to itself.
final class LedgerContext implements CommandContext {
  LedgerContext({
    required this._today,
    required this._stampTrash,
    required this._trashLetsGo,
    required this.problem,
    required this._newId,
    required this._changed,
    required this._forget,
    required this._signal,
    required this._keep,
  });

  final DateTime Function() _today;

  // Asked each time: a book read again may bring a count of its own.
  final TrashStamp Function() _stampTrash;
  final bool Function(TrashStamp? since) _trashLetsGo;
  final String Function() _newId;
  final void Function(Set<Topic> topics) _changed;
  final void Function(Set<Topic> topics) _forget;
  final void Function() _signal;
  final void Function(WriteBatch batch) _keep;

  @override
  final ValueNotifier<LedgerProblem?> problem;

  @override
  DateTime get today => _today();

  @override
  TrashStamp stampTrash() => _stampTrash();

  @override
  bool trashLetsGo(TrashStamp? since) => _trashLetsGo(since);

  @override
  void report(LedgerProblem refused) => problem.value = refused;

  @override
  String newId() => _newId();

  @override
  void changed(Set<Topic> topics) => _changed(topics);

  @override
  void forget(Set<Topic> topics) => _forget(topics);

  @override
  void signal() => _signal();

  @override
  void keep(WriteBatch batch) => _keep(batch);
}
