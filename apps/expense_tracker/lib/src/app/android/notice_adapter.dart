import '../../features/captures/model/notice_feed.dart';
import 'platform_channel.dart';

/// [NoticePort] on the phone (`NoticesHandler.kt`).
final class AndroidNoticePort implements NoticePort {
  const AndroidNoticePort();

  @override
  Future<bool> allowed() async =>
      await platformChannel.invokeMethod<bool>('noticesAllowed') ?? false;

  @override
  Future<void> openSettings() =>
      platformChannel.invokeMethod<void>('openNoticeSettings');
}
