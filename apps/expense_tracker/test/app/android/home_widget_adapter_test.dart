import 'package:expense_tracker/src/app/android/home_widget_adapter.dart';
import 'package:expense_tracker/src/app/android/platform_channel.dart';
import 'package:expense_tracker/src/core/messages/widget_messages.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// What the app asks the phone of its home screen (WidgetsHandler.kt).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  void answer(Object? Function(MethodCall call) with_) {
    messenger.setMockMethodCallHandler(
      platformChannel,
      (call) async => with_(call),
    );
    addTearDown(
      () => messenger.setMockMethodCallHandler(platformChannel, null),
    );
  }

  test('shops are listed only while 一鍵記 or 今天和本月 is placed', () async {
    var placed = <String>[];
    answer((call) => call.method == 'placedWidgets' ? placed : null);
    expect(await androidListsUsual(), isFalse);
    placed = ['summary', 'budget', 'today'];
    expect(await androidListsUsual(), isFalse);
    placed = ['summary', 'usual'];
    expect(await androidListsUsual(), isTrue);
    placed = ['combined'];
    expect(await androidListsUsual(), isTrue);
  });

  test('a widget is asked for by the name the phone knows', () async {
    final asked = <Object?>[];
    Object? can = true;
    answer((call) {
      asked.add((call.method, (call.arguments as Map)['kind']));
      return can;
    });
    expect(await androidPinWidget(HomeWidgetKind.today), isTrue);
    expect(asked, [('pinWidget', 'today')]);
    can = false;
    expect(await androidPinWidget(HomeWidgetKind.usual), isFalse);
    can = null;
    expect(await androidPinWidget(HomeWidgetKind.usual), isFalse);
  });
}
