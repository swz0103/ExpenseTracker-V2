import 'dart:io';

import 'package:expense_tracker/src/app/saved_choices.dart';
import 'package:expense_tracker/src/core/platform/memory_keystore.dart';
import 'package:expense_tracker/src/core/platform/saved_state.dart';
import 'package:expense_tracker/src/core/platform/state_folder.dart';
import 'package:vault/backup_security.dart' show DeviceKeyWrapper;

/// [state] read from the settings kept in [files], as the app opens each
/// part at its start (`SavedChoices.open`), and kept there from now on.
Future<T> keptIn<T extends SavedState<Enum>>(
  T state,
  Directory files, {
  DeviceKeyWrapper? keystore,
}) async {
  final folder = await StateFolder.open(
    files,
    parts: SavedChoices.parts,
    keystore: keystore ?? MemoryKeystore.instance,
  );
  await folder.keep(state);
  return state;
}
