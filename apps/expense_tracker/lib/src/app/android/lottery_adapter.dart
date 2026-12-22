import 'dart:io';

import '../../core/platform/bounded_https.dart';
import '../../features/lottery/model/lottery_feed.dart';

/// [LotteryPort] on the phone: the Ministry of Finance's public file of
/// the last six draws. A plain GET, the same from every phone: it says
/// nothing of the book (docs/privacy.md).
final class MinistryLotteryPort implements LotteryPort {
  const MinistryLotteryPort({this._client = BoundedHttps.client});

  /// Makes the client a download goes through; another in tests.
  final HttpClient Function() _client;

  static final feedUri = Uri.https('invoice.etax.nat.gov.tw', '/invoice.xml');

  /// The most the file may be: it is some 3 KB.
  static const maxFeedBytes = 256 * 1024;

  /// How long the answer is waited for, and how long it may stop arriving.
  static const answerWait = Duration(seconds: 30);

  @override
  Future<String> feed() async {
    final client = _client();
    try {
      final response = await BoundedHttps.open(
        client,
        'GET',
        feedUri,
        allowed: (to) => to.host == feedUri.host,
        wait: answerWait,
      );
      if (response.statusCode != 200) throw HttpRefused(response.statusCode);
      return await BoundedHttps.text(
        response,
        maxFeedBytes,
        uri: feedUri,
        stall: answerWait,
      );
    } finally {
      client.close(force: true);
    }
  }
}
