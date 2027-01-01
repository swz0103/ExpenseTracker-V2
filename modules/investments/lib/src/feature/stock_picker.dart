import 'package:design/design_system.dart';
import 'package:design/search_box.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:domain/investments.dart' show Holding;
import 'package:flutter/material.dart';

import '../calc/stock_names.dart';
import '../model/words.dart';

/// Asks which stock, by its code or name, of those [names] gives, the
/// stocks [held] to choose from until something is typed; a code it does
/// not list is taken as typed. The code, or null when closed.
Future<String?> pickStock(
  BuildContext context, {
  required Future<StockNames> names,
  required List<Holding> held,
  String title = PastWords.pickStock,
}) => showSheet<String>(
  context,
  height: 0.8,
  (_) => _StockPicker(names: names, held: held, title: title),
);

class _StockPicker extends StatefulWidget {
  const _StockPicker({
    required this.names,
    required this.held,
    required this.title,
  });

  final Future<StockNames> names;
  final List<Holding> held;
  final String title;

  @override
  State<_StockPicker> createState() => _StockPickerState();
}

class _StockPickerState extends State<_StockPicker> {
  final _typed = TextEditingController();
  var _names = StockNames.none;
  var _read = false;

  @override
  void initState() {
    super.initState();
    _take().ignore();
  }

  Future<void> _take() async {
    final names = await widget.names;
    if (!mounted) return;
    setState(() {
      _names = names;
      _read = true;
    });
  }

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  void _pick(String code) => Navigator.of(context).pop(code);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _typed,
    builder: (context, _) {
      final typed = _typed.text.trim();
      final found = typed.isEmpty
          ? [for (final h in widget.held) (h.code, h.name)]
          : _names.like(typed, most: 30);
      final code = stockCodeIn(typed);
      return Padding(
        padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: TextSize.heading,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: Space.s3),
            TextField(
              controller: _typed,
              autofocus: true,
              textInputAction: TextInputAction.done,
              decoration: searchBoxLook(
                context,
                hint: PastWords.findStock,
                onClear: typed.isEmpty ? null : _typed.clear,
                onSheet: true,
              ),
            ),
            const SizedBox(height: Space.s2),
            Expanded(
              child: ListView(
                children: [
                  for (final (code, name) in found) _row(code, name),
                  if (code != null && !found.any((s) => s.$1 == code))
                    _row(code, PastWords.useCode(code), known: false)
                  else if (found.isEmpty && typed.isNotEmpty)
                    EmptyState.inline(
                      _read ? PastWords.notFound : PastWords.reading,
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );

  Widget _row(String code, String name, {bool known = true}) => InkWell(
    onTap: () => _pick(code),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: Space.target),
      child: Row(
        children: [
          Expanded(
            child: Text(
              name,
              style: const TextStyle(
                fontSize: TextSize.title,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (known && code != name) Text(code, style: mutedSmall),
        ],
      ),
    ),
  );
}
