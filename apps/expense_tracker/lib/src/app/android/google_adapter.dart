import '../../core/platform/errands.dart';
import 'platform_channel.dart';

/// An access token of the phone's Google account, from [method] of
/// `GoogleHandler.kt`: each asks for one thing the app does with the
/// account. Null when the person did not allow it, or, without
/// [interactive], has not yet. Asking with [interactive] may show Google's
/// sign-in: a trip out of the app.
Future<String?> androidGoogleToken(String method, {required bool interactive}) {
  Future<String?> ask() => platformChannel.invokeMethod<String>(method, {
    'interactive': interactive,
  });
  return interactive ? Errands.run(ask) : ask();
}

/// Tells Google to forget [token], which it refused or the person no
/// longer wants used.
Future<void> androidClearGoogleToken(String token) =>
    platformChannel.invokeMethod<void>('clearGoogleToken', {'token': token});
