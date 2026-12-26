import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:design/app_mark.dart';
import 'package:design/design_system.dart';
import 'package:design/display/amount.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/words/words.dart';

import '../core/diagnostics/error_log.dart';
import '../core/diagnostics/error_steps.dart';
import '../core/messages/legal_messages.dart';
import 'about_legal.dart';

/// The texts a component comes under, as [LicenseRegistry] holds them.
typedef ComponentLicense = ({
  String name,
  LicenseKind kind,
  List<LicenseEntry> texts,
});

/// Every component the build carries, by name: the Dart packages Flutter
/// finds itself, and those it does not (BundledLicenses, registered as the
/// app starts). The app itself is left out: its own card says it.
Future<List<ComponentLicense>> readComponents() async {
  final texts = <String, List<LicenseEntry>>{};
  await for (final entry in LicenseRegistry.licenses) {
    for (final name in entry.packages) {
      (texts[name] ??= []).add(entry);
    }
  }
  final names = texts.keys.toList()
    ..remove(LicenseWords.appPackage)
    ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  return [
    for (final name in names)
      (
        name: name,
        kind: LicenseKind.of([
          for (final entry in texts[name]!) licenseText(entry),
        ]),
        texts: texts[name]!,
      ),
  ];
}

/// The whole of [entry] as one text.
String licenseText(LicenseEntry entry) => switch (entry) {
  LicenseEntryWithLineBreaks(:final text) => text,
  _ => [for (final p in entry.paragraphs) p.text].join('\n\n'),
};

/// 關於 › 開源授權: the app's own notice on the card at the top (GPL-3.0
/// with its additional permission, no warranty, the whole text and where
/// the source is); under it the components, gathered by kind of license
/// and folded, each opening its text (2026-12-25; Flutter's own page
/// lists some two hundred of them one under another).
class LicensesPage extends StatefulWidget {
  const LicensesPage({super.key});

  @override
  State<LicensesPage> createState() => _LicensesPageState();
}

class _LicensesPageState extends State<LicensesPage> {
  final Future<List<ComponentLicense>> _components = _read();

  static Future<List<ComponentLicense>> _read() async {
    try {
      return await readComponents();
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.licenses, error, stack);
      rethrow;
    }
  }

  void _open(String name, Future<List<LicenseEntry>> texts) =>
      openFullScreen<void>(
        context,
        (_) => LicenseTextPage(title: name, texts: texts),
      );

  /// The app's own license, as BundledLicenses registers it.
  Future<List<LicenseEntry>> _own() => LicenseRegistry.licenses
      .where((entry) => entry.packages.contains(LicenseWords.appPackage))
      .toList();

  @override
  Widget build(BuildContext context) => LegalPage(
    title: LicenseWords.title,
    children: [
      const LegalHero(
        mark: ClipRRect(
          borderRadius: BorderRadius.all(Radius.circular(Radii.large)),
          child: AppMark(size: 52),
        ),
        title: LicenseWords.own,
        detail: LicenseWords.ownDetail,
      ),
      CardRow([
        PanelButton(
          LicenseWords.wholeText,
          onTap: () => _open(Words.appName, _own()),
        ),
        const CopyLink(
          LicenseWords.copySource,
          link: LicenseWords.repository,
          copied: LicenseWords.sourceCopied,
        ),
      ]),
      const RuleHead(LicenseWords.components),
      FutureBuilder(
        future: _components,
        builder: (context, read) => switch (read) {
          AsyncSnapshot(hasError: true) => const Text(
            LicenseWords.unread,
            style: mutedSmall,
          ),
          AsyncSnapshot(:final data?) => _kinds(data),
          _ => const Padding(
            padding: EdgeInsets.all(Space.s5),
            child: Center(child: CircularProgressIndicator()),
          ),
        },
      ),
    ],
  );

  /// The components of each kind there is one of, the largest first.
  Widget _kinds(List<ComponentLicense> all) {
    final byKind = <LicenseKind, List<ComponentLicense>>{};
    for (final component in all) {
      (byKind[component.kind] ??= []).add(component);
    }
    final kinds = byKind.entries.toList()
      ..sort((a, b) => b.value.length.compareTo(a.value.length));
    return GroupBox(
      color: AppColors.surface,
      padding: const EdgeInsets.symmetric(vertical: Space.s1),
      child: Column(
        children: [
          for (final MapEntry(key: kind, value: of) in kinds)
            FoldRow(
              key: ValueKey(kind),
              title: kind.label,
              detail: countOf(of.length, CountUnit.pieces),
              child: (_) => Padding(
                padding: const EdgeInsets.fromLTRB(
                  Space.s3,
                  0,
                  Space.s3,
                  Space.s3,
                ),
                child: Wrap(
                  spacing: Space.s2,
                  runSpacing: Space.s2,
                  children: [
                    for (final component in of)
                      ChoicePill(
                        label: component.name,
                        selected: false,
                        onTap: () => _open(
                          component.name,
                          Future.value(component.texts),
                        ),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The license texts of one component, paragraph by paragraph.
class LicenseTextPage extends StatelessWidget {
  const LicenseTextPage({super.key, required this.title, required this.texts});

  final String title;
  final Future<List<LicenseEntry>> texts;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.paper,
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.s5),
        child: Column(
          children: [
            CenterHeader(title, onBack: () => Navigator.of(context).pop()),
            Expanded(
              child: FutureBuilder(
                future: texts,
                builder: (context, read) => _lines([
                  for (final (i, entry) in (read.data ?? const []).indexed) ...[
                    if (i > 0) null,
                    ...entry.paragraphs,
                  ],
                ]),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  /// The paragraphs, a line between one text and the next (null); built as
  /// they come into sight, as some run to thousands.
  Widget _lines(List<LicenseParagraph?> lines) => ListView.builder(
    padding: const EdgeInsets.only(bottom: Space.s6),
    itemCount: lines.length,
    itemBuilder: (context, i) => switch (lines[i]) {
      null => const Divider(height: Space.s6),
      final line => Padding(
        padding: EdgeInsets.only(
          top: Space.s2,
          left: line.indent > 0 ? line.indent * Space.s3 : 0,
        ),
        child: Text(
          line.text,
          textAlign: line.indent == LicenseParagraph.centeredIndent
              ? TextAlign.center
              : null,
          style: const TextStyle(fontSize: TextSize.small, height: 1.4),
        ),
      ),
    },
  );
}
