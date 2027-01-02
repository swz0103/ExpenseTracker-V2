import 'package:flutter/widgets.dart';

import 'package:design/dialogs.dart';

import '../core/ledger/ledger.dart';
import '../core/ledger/persistence/renamed_starters.dart';
import '../core/messages/loading_messages.dart';

/// Tells what of the book is under another category than before
/// ([found]), then keeps it: reports of past months move, so it is never
/// kept before the person was told. The app stopped before then, it is
/// found and told again as the book next opens.
Future<void> tellReconnected(
  BuildContext context,
  Ledger ledger,
  List<Reconnected> found,
) async {
  if (found.isEmpty) return;
  await tell(context, reconnectedTitle, reconnectedBody(found));
  ledger.categoryCommands.keepStanding({for (final f in found) f.id});
}
