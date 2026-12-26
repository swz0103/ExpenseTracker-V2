import 'package:expense_tracker/src/app/about_licenses.dart';
import 'package:expense_tracker/src/core/messages/legal_messages.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/places.dart';

const _mit = 'Copyright\n\nPermission is hereby granted, free of\ncharge, to';
const _bsd = 'Redistribution and use in source and binary forms, with';

void main() {
  setUp(() {
    LicenseRegistry.reset();
    LicenseRegistry.addLicense(
      () => Stream.fromIterable(const [
        LicenseEntryWithLineBreaks([
          LicenseWords.appPackage,
        ], 'GNU GENERAL PUBLIC LICENSE\n\nVersion 3'),
        LicenseEntryWithLineBreaks(['beta', 'Alpha'], _mit),
        LicenseEntryWithLineBreaks(['gamma'], _bsd),
        LicenseEntryWithLineBreaks(['Alpha'], 'NOTICE of Alpha'),
        LicenseEntryWithLineBreaks(['delta'], 'All of it may be used.'),
      ]),
    );
  });
  tearDown(LicenseRegistry.reset);

  test('a kind is told by the text, however its lines are broken', () {
    expect(LicenseKind.of(['NOTICE', _mit]), LicenseKind.mit);
    expect(LicenseKind.of([_bsd]), LicenseKind.bsd);
    expect(LicenseKind.of(['Apache License\nVersion 2.0']), LicenseKind.apache);
    expect(LicenseKind.of(['anything']), LicenseKind.other);
    expect(LicenseKind.of(const []), LicenseKind.other);
  });

  test('the components by name, the app itself left out', () async {
    final read = await readComponents();
    expect(
      [for (final c in read) (c.name, c.kind, c.texts.length)],
      [
        ('Alpha', LicenseKind.mit, 2),
        ('beta', LicenseKind.mit, 1),
        ('delta', LicenseKind.other, 1),
        ('gamma', LicenseKind.bsd, 1),
      ],
    );
  });

  testWidgets('the app\'s own notice, then the components folded by kind, '
      'each opening its texts', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    await tester.pumpWidget(const MaterialApp(home: LicensesPage()));
    await tester.pumpAndSettle();
    // GPL-3.0's appropriate legal notices: the license and no warranty.
    expect(find.textContaining('GPL-3.0'), findsOneWidget);
    expect(find.textContaining('不提供任何擔保'), findsOneWidget);
    expect(find.text('Alpha'), findsNothing);
    await tester.tap(find.bySemanticsLabel('MIT，2 個'));
    await tester.pumpAndSettle();
    expect(find.text('Alpha'), findsOneWidget);
    expect(find.text('beta'), findsOneWidget);
    expect(find.text('gamma'), findsNothing);
    await go(tester, ['Alpha']);
    expect(find.byType(LicenseTextPage), findsOneWidget);
    expect(find.textContaining('free of charge'), findsOneWidget);
    expect(find.text('NOTICE of Alpha'), findsOneWidget);
    Navigator.of(tester.element(find.byType(LicenseTextPage))).pop();
    await tester.pumpAndSettle();
    await go(tester, [LicenseWords.wholeText]);
    expect(find.text('Version 3'), findsOneWidget);
    Navigator.of(tester.element(find.byType(LicenseTextPage))).pop();
    await tester.pumpAndSettle();
    await go(tester, [LicenseWords.copySource]);
    await tester.pump();
    expect(copied, LicenseWords.repository);
  });

  testWidgets('components that cannot be read are said to be', (tester) async {
    LicenseRegistry.reset();
    LicenseRegistry.addLicense(
      () => Stream.error(const FormatException('no notices')),
    );
    await tester.pumpWidget(const MaterialApp(home: LicensesPage()));
    // Not settled: the mark of reading turns until it has failed.
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    expect(find.text(LicenseWords.unread), findsOneWidget);
  });
}
