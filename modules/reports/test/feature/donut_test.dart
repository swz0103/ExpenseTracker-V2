import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_reports/src/feature/donut.dart';

void main() {
  testWidgets('a donut draws its parts', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Center(
          child: Donut(
            slices: [(3, Colors.red), (1, Colors.blue)],
            size: 80,
            center: Text('4'),
          ),
        ),
      ),
    );
    expect(find.byType(Donut), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
  });
}
