import '../../core/messages/widget_messages.dart';
import 'platform_channel.dart';

/// Asks the home-screen widgets to read their snapshot again
/// (`WidgetsHandler.kt`); nothing when there are none.
Future<void> androidRefreshWidgets() =>
    platformChannel.invokeMethod<void>('refreshWidgets');

/// Whether a widget that lists what is recorded again and again
/// ([HomeWidgetKind.listsUsual]) is on the home screen now.
Future<bool> androidListsUsual() async {
  final placed =
      await platformChannel.invokeListMethod<String>('placedWidgets') ??
      const [];
  return HomeWidgetKind.values.any(
    (kind) => kind.listsUsual && placed.contains(kind.name),
  );
}

/// Asks the phone to put [kind] on the home screen, which then asks the
/// person; false when its home screen takes none that way.
Future<bool> androidPinWidget(HomeWidgetKind kind) async =>
    await platformChannel.invokeMethod<bool>('pinWidget', {
      'kind': kind.name,
    }) ??
    false;
