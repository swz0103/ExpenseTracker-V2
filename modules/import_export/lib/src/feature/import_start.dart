import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

import '../model/words.dart';
import 'import_steps.dart';

/// Step one of an import: what a file looks like, then 選檔案 and 貼上.
class ImportStart extends StatelessWidget {
  const ImportStart({
    super.key,
    required this.invoices,
    required this.color,
    required this.onPaste,
    required this.onPickFile,
  });

  /// Whether e-invoices are read, not a CSV.
  final bool invoices;
  final Color color;
  final VoidCallback onPaste;

  /// Null where no file can be picked: only pasting is offered.
  final VoidCallback? onPickFile;

  @override
  Widget build(BuildContext context) {
    final pick = onPickFile;
    final paste = AcrossCard(
      glyph: Glyph.clipboard,
      color: color,
      title: ImportPageWords.paste,
      onTap: onPaste,
      half: pick != null,
    );
    return ListView(
      padding: importPadding,
      children: [
        const ImportSteps(1),
        if (invoices) ...[
          GroupBox(
            child: Text(
              ImportPageWords.invoiceExample,
              style: const TextStyle(fontSize: TextSize.small, height: 1.5),
            ),
          ),
          const SizedBox(height: Space.s2),
          const Text(importInvoicesHint, style: mutedSmall),
        ] else ...[
          SampleTable(color: color),
          const SizedBox(height: Space.s2),
          Text(ImportPageWords.csvNeeds, style: mutedSmall),
        ],
        const SizedBox(height: Space.s5),
        if (pick == null)
          paste
        else
          CardGrid([
            AcrossCard(
              glyph: Glyph.records,
              color: color,
              title: ImportPageWords.pickFile,
              onTap: pick,
              half: true,
            ),
            paste,
          ], gap: Space.s2),
      ],
    );
  }
}

/// Around what an import's page lists.
const importPadding = EdgeInsets.fromLTRB(
  Space.s5,
  Space.s1,
  Space.s5,
  Space.s6,
);

/// A CSV as a table: the names of its columns, and two lines of it.
class SampleTable extends StatelessWidget {
  const SampleTable({super.key, required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(Radii.large),
    // As wide as the page, each column as its widest cell asks; with
    // large words all of it is drawn smaller, no day or amount broken.
    child: LayoutBuilder(
      builder: (context, room) => FittedBox(
        fit: BoxFit.scaleDown,
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: room.maxWidth),
          child: Table(
            defaultColumnWidth: const IntrinsicColumnWidth(flex: 1),
            children: [
              _line(
                ImportPageWords.csvColumns,
                tintOf(color, 0.32),
                TextStyle(
                  fontSize: TextSize.small,
                  fontWeight: FontWeight.w700,
                  color: deepOf(color),
                ),
              ),
              for (final (i, line) in ImportPageWords.csvLines.indexed)
                _line(
                  line,
                  tintOf(color, i.isEven ? 0.12 : 0.18),
                  const TextStyle(fontSize: TextSize.small),
                ),
            ],
          ),
        ),
      ),
    ),
  );

  TableRow _line(List<String> cells, Color fill, TextStyle style) => TableRow(
    decoration: BoxDecoration(color: fill),
    children: [
      for (final cell in cells)
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: Space.s1,
            vertical: Space.s2,
          ),
          child: Text(
            cell,
            textAlign: TextAlign.center,
            maxLines: 1,
            style: style,
          ),
        ),
    ],
  );
}
