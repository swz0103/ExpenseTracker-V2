import 'package:expense_tracker/src/app/platform_services.dart';
import 'package:expense_tracker/src/app/settings_search.dart';
import 'package:design/findable.dart';
import 'package:design/keys.dart';
import 'package:expense_tracker/src/core/messages/flow_messages.dart';
import 'package:design/setting_topic.dart';
import 'package:expense_tracker/src/core/navigation/nav.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/places.dart';

/// Opens 設定, presses its magnifier and types [words].
Future<void> search(WidgetTester tester, String words) async {
  // 設定 is below the screen of a small phone with large text.
  await go(tester, ['更多', '設定'], scroll: true);
  await tester.tap(find.byKey(Keys.searchSettings));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), words);
  await tester.pumpAndSettle();
}

/// A setting four taps away, found by typing a word of it.
void main() {
  test('a setting is found by its name or another word for it', () {
    expect([for (final t in findSettings('震動')) t.topic.name], ['震動']);
    expect(
      [for (final t in findSettings('截圖')) t.page],
      [SettingsDestination.security],
    );
    expect([for (final t in findSettings('深色')) t.topic.name], ['外觀']);
    // The lock's own settings, each on the page that has it.
    expect(
      [for (final t in findSettings('指紋')) (t.topic.name, t.page)],
      [('生物辨識解鎖', SettingsDestination.security)],
    );
    expect(
      [for (final t in findSettings('上鎖')) (t.topic.name, t.page)],
      [('自動上鎖', SettingsDestination.security)],
    );
    expect([for (final t in findSettings('離開')) t.topic.name], ['自動上鎖']);
    expect([for (final t in findSettings('google')) t.topic.name], ['雲端硬碟備份']);
    expect(findSettings('  '), isEmpty);
    expect(findSettings('不存在的設定'), isEmpty);
  });

  test('券商手續費折扣 is found by 手續費, 折扣, 券商 and 股票, on its page '
      '(settings search keywords)', () {
    for (final word in ['手續費', '折扣', '券商', '股票']) {
      expect(
        [for (final t in findSettings(word)) (t.topic.name, t.page)],
        contains(('券商手續費折扣', SettingsDestination.brokerFee)),
        reason: word,
      );
    }
  });

  test('從 Gmail 帶入, which a broker\'s statements and a card\'s bill are '
      'read behind, is found by what each is called', () {
    for (final word in [
      '證券',
      '對帳單',
      '證券對帳單',
      '股票',
      '交易',
      '券商',
      '投資',
      '信用卡帳單',
    ]) {
      expect(
        [for (final t in findSettings(word)) (t.topic.name, t.page)],
        contains(('從 Gmail 帶入', SettingsDestination.importExport)),
        reason: word,
      );
    }
    // Where no mail is read, none of them leads to it.
    final offered = offeredTopics(const PlatformServices());
    expect(findSettings('對帳單', among: offered), isEmpty);
  });

  test('search offers only what this phone and build show: no updates '
      'outside the sideload build, no sample reset outside the preview, no '
      'fingerprint, lock, screen hiding, notices or mail without them', () {
    final offered = offeredTopics(const PlatformServices());
    for (final word in [
      '自動檢查',
      '範例',
      '指紋',
      '上鎖',
      '現在鎖上',
      '截圖',
      '日曆',
      '每日',
      '刷卡通知',
      'gmail',
      '刷卡自動入帳',
    ]) {
      expect(findSettings(word, among: offered), isEmpty, reason: word);
    }
    expect(findSettings('刷卡通知'), isNotEmpty);
    expect(findSettings('gmail'), isNotEmpty);
    expect(findSettings('刷卡自動入帳'), isNotEmpty);
    // 版本, 匯入 CSV and 最近刪除 are on every phone.
    expect(
      [for (final t in findSettings('版本', among: offered)) t.topic.name],
      ['版本與更新'],
    );
    expect([
      for (final t in findSettings('csv', among: offered)) t.topic.name,
    ], contains('匯入 CSV'));
    expect(
      [for (final t in findSettings('刪除', among: offered)) t.topic.name],
      ['最近刪除'],
    );
  });

  testWidgets('a build that cannot update itself does not offer '
      '自動檢查新版本', (tester) async {
    await loadFonts();
    await show(tester, 360, 1);
    await search(tester, '自動檢查');
    expect(find.text('找不到這個設定'), findsOneWidget);
  });

  test('every page of the settings has something to find', () {
    expect({
      for (final t in settingTopics) t.page,
    }, SettingsDestination.values.toSet());
  });

  testWidgets('typing shows the settings found; one opens its page', (
    tester,
  ) async {
    await loadFonts();
    await show(tester, 360, 1);
    await search(tester, '震動');
    expect(find.bySemanticsLabel('震動，在外觀與操作'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('震動，在外觀與操作'));
    await tester.pumpAndSettle();
    expect(find.text('外觀與操作'), findsWidgets);
    expect(find.text('標準'), findsOneWidget, reason: 'the 震動 card');

    await go(tester, []);
    await show(tester, 360, 1);
    await search(tester, '沒有這個');
    expect(find.text('找不到這個設定'), findsOneWidget);
  });

  testWidgets('the magnifier opens the field, ready to type, over the page; '
      'the ✕ in its place puts it away with what was typed', (tester) async {
    await loadFonts();
    final handle = tester.ensureSemantics();
    await show(tester, 360, 1);
    await go(tester, ['更多', '設定']);
    final button = find.byKey(Keys.searchSettings);
    final card = find.byKey(Keys.tool(SettingsDestination.about.label));
    expect(find.byType(TextField), findsNothing);
    expect(find.byTooltip('搜尋設定'), findsOneWidget);

    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.byTooltip('關閉搜尋'), findsOneWidget);
    expect(tester.testTextInput.isVisible, isTrue, reason: 'ready to type');
    expect(card, findsOneWidget, reason: 'nothing typed yet');
    await tester.enterText(find.byType(TextField), '震動');
    await tester.pumpAndSettle();
    expect(card, findsNothing);
    expect(find.bySemanticsLabel('震動，在外觀與操作'), findsOneWidget);

    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(card, findsOneWidget);
    // Opened again, it is empty.
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );
    // Back puts it away too, before it leaves 設定.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(card, findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(card, findsNothing);
    handle.dispose();
  });

  test('search folds 臺 and 台, full and half width, case and spaces', () {
    const topic = SettingTopic('新台幣帳戶', words: ['Wi-Fi 上傳']);
    for (final typed in ['新臺幣', '新 台 幣', 'wi-fi', 'ＷＩ－ＦＩ', 'Wi-Fi上傳', '　帳戶']) {
      expect(topic.matches(typed), isTrue, reason: typed);
    }
    expect(topic.matches('臺北'), isFalse);
    expect(topic.matches('　'), isFalse);
    expect([for (final t in findSettings('ＧＯＯＧＬＥ')) t.topic.name], ['雲端硬碟備份']);
    expect([for (final t in findSettings('匯入csv')) t.topic.name], ['匯入 CSV']);
    expect([for (final t in findSettings('最近 刪除')) t.topic.name], ['最近刪除']);
    // Pasted from the web with a zero-width space in it.
    expect(
      [for (final t in findSettings('最近\u200B刪除')) t.topic.name],
      ['最近刪除'],
    );
  });

  /// What the screen reader is told to say, as it is told.
  List<String> listen(WidgetTester tester) {
    final said = <String>[];
    tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<Object?>(
      SystemChannels.accessibility,
      (message) async {
        final data = (message! as Map)['data'] as Map;
        if (data['message'] case final String words) said.add(words);
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger
          .setMockDecodedMessageHandler<Object?>(
            SystemChannels.accessibility,
            null,
          ),
    );
    return said;
  }

  /// The accent frame drawn over [name]'s card, or null.
  Decoration? frameOn(WidgetTester tester, String name) {
    final findable = find.byWidgetPredicate(
      (w) => w is Findable && w.topic.name == name,
    );
    final framed = find.descendant(
      of: findable,
      matching: find.byWidgetPredicate(
        (w) => w is Container && w.foregroundDecoration != null,
      ),
    );
    return framed.evaluate().isEmpty
        ? null
        : tester.widget<Container>(framed.first).foregroundDecoration;
  }

  testWidgets('a setting found opens its page on it: scrolled into view, '
      'framed for a moment and said', (tester) async {
    await loadFonts();
    final said = listen(tester);
    // Short and with large text, so 券商最低手續費, the last of its
    // page, starts below the screen.
    await show(tester, 360, 2, height: 640);
    await search(tester, '券商');
    await tester.tap(find.bySemanticsLabel('券商最低手續費，在券商手續費'));
    await tester.pump();
    await tester.pump();
    final card = find.byWidgetPredicate(
      (w) => w is Findable && w.topic.name == '券商最低手續費',
    );
    expect(frameOn(tester, '券商最低手續費'), isNotNull);
    expect(frameOn(tester, '外觀'), isNull, reason: 'only the one found');
    expect(said, ['已找到「券商最低手續費」']);
    await tester.pump(const Duration(milliseconds: 400));
    final rect = tester.getRect(card);
    expect(rect.top, greaterThanOrEqualTo(0));
    expect(rect.bottom, lessThanOrEqualTo(640));
    // The frame fades once its moment is over; nothing is said again.
    await tester.pumpAndSettle();
    expect(frameOn(tester, '券商最低手續費'), isNull);
    expect(said, hasLength(1));
  });

  testWidgets('with less motion asked for, the frame stays and does not '
      'fade', (tester) async {
    await loadFonts();
    listen(tester);
    await show(tester, 360, 1, still: true);
    await search(tester, '觸感');
    await tester.tap(find.bySemanticsLabel('震動，在外觀與操作'));
    await tester.pumpAndSettle();
    expect(frameOn(tester, '震動'), isNotNull);
    await tester.pump(const Duration(seconds: 5));
    expect(frameOn(tester, '震動'), isNotNull);
  });

  testWidgets('a page opened from its card marks nothing', (tester) async {
    await loadFonts();
    final said = listen(tester);
    await show(tester, 360, 1);
    await go(tester, ['更多', '設定', '外觀與操作']);
    for (final name in ['外觀', '震動', '首頁區塊']) {
      expect(frameOn(tester, name), isNull, reason: name);
    }
    expect(said, isEmpty);
  });

  testWidgets('a setting found and shown says nothing more', (tester) async {
    await loadFonts();
    listen(tester);
    await show(tester, 360, 1);
    await search(tester, '觸感');
    await tester.tap(find.bySemanticsLabel('震動，在外觀與操作'));
    await tester.pump();
    await tester.pump(findGrace);
    await tester.pump();
    expect(frameOn(tester, '震動'), isNotNull);
    expect(find.text(FlowWords.notOnThisPhone), findsNothing);
  });
}
