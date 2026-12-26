import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:flutter/widgets.dart';
import 'package:ledger_captures/ledger_captures.dart' show CaptureWords;

import '../core/ledger/ledger.dart';

/// The way to 通知匣 in 首頁's title row, with how many purchases wait
/// there. 首頁 alone has it (2026-12-25).
class InboxButton extends StatefulWidget {
  const InboxButton(this.ledger, {super.key, required this.onOpen});

  final Ledger ledger;

  /// Opens 通知匣.
  final VoidCallback onOpen;

  @override
  State<InboxButton> createState() => _InboxButtonState();
}

class _InboxButtonState extends State<InboxButton> {
  late Listenable _captures;
  late int _waiting;

  @override
  void initState() {
    super.initState();
    _follow();
  }

  @override
  void didUpdateWidget(InboxButton old) {
    super.didUpdateWidget(old);
    if (old.ledger == widget.ledger) return;
    _captures.removeListener(_count);
    _follow();
  }

  @override
  void dispose() {
    _captures.removeListener(_count);
    super.dispose();
  }

  void _follow() {
    _captures = widget.ledger.watch(const {Topic.captures})
      ..addListener(_count);
    _waiting = widget.ledger.captures.waiting.length;
  }

  /// Built again only once another number waits: not as the amounts are
  /// hidden, which it has none of.
  void _count() {
    final waiting = widget.ledger.captures.waiting.length;
    if (waiting != _waiting) setState(() => _waiting = waiting);
  }

  @override
  Widget build(BuildContext context) => HeaderButton(
    glyph: Glyph.inbox,
    label: CaptureWords.open(_waiting),
    count: _waiting,
    onTap: widget.onOpen,
  );
}
