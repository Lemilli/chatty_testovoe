// Rare scenarios found while testing on an iPhone SE and auditing the code.
import 'dart:async';
import 'dart:io';

import 'package:chatty/core/api.dart';
import 'package:chatty/core/l10n.dart';
import 'package:chatty/core/models.dart';
import 'package:chatty/core/providers.dart';
import 'package:chatty/core/voice.dart';
import 'package:chatty/features/chat/chat_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

const _user = User(
  name: 'Alibek',
  nativeLanguage: 'ru',
  level: Level.intermediate,
  interests: ['travel'],
  settings: UserSettings(),
);

/// Replies only when the test says so, and can hold more conversations.
class SlowApi extends FakeApi {
  Completer<void>? gate;
  List<Conversation> conversations = [FakeApi.conv('travel')];
  bool deleteFails = false;
  Stats stats = const Stats(streakDays: 1, wordsToday: 12, accuracy: 0.5, messagesTotal: 2);

  @override
  Future<({Message user, Message tutor})> sendMessage(
    String conversationId, {
    required String text,
    required String clientId,
    required String input,
  }) async {
    if (gate != null) await gate!.future;
    return super.sendMessage(conversationId, text: text, clientId: clientId, input: input);
  }

  @override
  Future<List<Conversation>> getConversations() async => [...conversations];

  @override
  Future<void> deleteConversation(String id) async {
    if (deleteFails) throw const ApiException('offline', kind: ApiErrorKind.offline);
    conversations.removeWhere((c) => c.id == id);
  }

  @override
  Future<Stats> getStats() async => stats;
}

Future<void> _home(WidgetTester tester, FakeApi api, {Size size = const Size(375, 667), SpeechInput? speech}) async {
  api.user = _user;
  final container = await pumpApp(tester, api, size: size, speech: speech);
  await container.read(profileProvider.notifier).create(_user);
  await settle(tester);
}

Future<void> _openFreeTalk(WidgetTester tester) async {
  await tester.tap(find.text('Free talk'));
  await settle(tester, 15);
}

String _field(WidgetTester tester) => tester
    .widget<TextField>(find.descendant(of: find.byType(ChatScreen), matching: find.byType(TextField)))
    .controller!
    .text;

/// The test font draws every letter as a full square, which makes text far wider than on a phone.
/// Layout checks use the Mac's San Francisco instead (the iPhone's system font).
Future<void> _loadSystemFont() async {
  final file = File('/System/Library/Fonts/SFNS.ttf');
  if (!file.existsSync()) return;
  final bytes = file.readAsBytesSync();
  for (final family in ['Roboto', 'CupertinoSystemText', 'CupertinoSystemDisplay', 'FlutterTest']) {
    await (FontLoader(family)..addFont(Future.value(ByteData.sublistView(bytes)))).load();
  }
}

void main() {
  setUpAll(_loadSystemFont);

  testWidgets('leaving the chat before Chatty replies does not crash', (tester) async {
    final api = SlowApi()..gate = Completer();
    await _home(tester, api);
    await _openFreeTalk(tester);

    await tester.enterText(find.byType(TextField), 'I like tea.');
    await settle(tester, 2);
    await tester.tap(find.bySemanticsLabel('Send'));
    await settle(tester, 3);
    await tester.tap(find.bySemanticsLabel('Back'));
    await settle(tester, 8);
    expect(find.byType(ChatScreen), findsNothing);

    api.gate!.complete(); // the reply arrives on Home
    await settle(tester, 5);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a tapped quick reply leaves the typed draft alone', (tester) async {
    final api = FakeApi();
    await _home(tester, api);
    await _openFreeTalk(tester);

    await tester.enterText(find.byType(TextField), 'My draft');
    await settle(tester, 2);
    await tester.tap(find.text('Probably Istanbul!'));
    await settle(tester, 10);

    expect(api.sends, 1);
    expect(_field(tester), 'My draft');
  });

  testWidgets('double-tapping Send does not start a recording', (tester) async {
    final api = FakeApi();
    final speech = FakeSpeechInput();
    await _home(tester, api, speech: speech);
    await _openFreeTalk(tester);

    await tester.enterText(find.byType(TextField), 'I like tea.');
    await settle(tester, 2);
    final send = tester.getCenter(find.bySemanticsLabel('Send'));
    await tester.tapAt(send);
    await tester.pump(const Duration(milliseconds: 120));
    await tester.tapAt(send); // lands on the mic that just replaced Send
    await settle(tester, 10);

    expect(api.sends, 1);
    expect(speech.starts, 0);
  });

  testWidgets('a long dictation is cut to the server limit', (tester) async {
    final api = FakeApi();
    final speech = FakeSpeechInput()..finalText = List.filled(300, 'word').join(' '); // 1499 chars
    await _home(tester, api, speech: speech);
    await _openFreeTalk(tester);

    await tester.tap(find.bySemanticsLabel('Record a voice reply'));
    await settle(tester, 3);
    speech.emit(VoiceText(speech.finalText, isFinal: false));
    await settle(tester, 2);
    await tester.tap(find.text('Done'));
    await settle(tester, 25);

    expect(_field(tester).length, maxMessageLength);
  });

  testWidgets('a conversation that could not be deleted comes back; a deleted one is gone', (tester) async {
    final api = SlowApi()
      ..conversations = [
        FakeApi.conv('travel'),
        Conversation(
          id: 'c2',
          topicId: 'food',
          title: 'Food',
          subtitle: 'A dish you love',
          lastMessagePreview: 'Pizza!',
          messageCount: 3,
          updatedAt: DateTime.now().subtract(const Duration(days: 1)),
        ),
      ]
      ..deleteFails = true;
    await _home(tester, api, size: const Size(393, 1600));

    Future<void> swipe() async {
      await tester.drag(find.text('Pizza!'), const Offset(-500, 0));
      await settle(tester, 10);
    }

    await swipe();
    expect(tester.takeException(), isNull);
    expect(find.text('Pizza!'), findsOneWidget); // restored, with an error toast

    api.deleteFails = false;
    await swipe();
    expect(tester.takeException(), isNull);
    expect(find.text('Pizza!'), findsNothing);
    expect(api.conversations.map((c) => c.id), ['c1']);
  });

  testWidgets('Home fits an iPhone SE with large text and big numbers', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final api = SlowApi()..stats = const Stats(streakDays: 999, wordsToday: 10000, accuracy: 1, messagesTotal: 5);
    await _home(tester, api);
    expect(tester.takeException(), isNull);
    expect(find.text('10000'), findsOneWidget);
  });

  test('Russian plurals under the stats numbers', () {
    final ru = S.of(AppLang.ru);
    expect([1, 2, 5, 11, 21, 22, 112].map(ru.dayStreak), [
      'день подряд',
      'дня подряд',
      'дней подряд',
      'дней подряд',
      'день подряд',
      'дня подряд',
      'дней подряд',
    ]);
    expect(ru.wordsToday(1), 'слово сегодня');
    expect(ru.wordsToday(3), 'слова сегодня');
    expect(ru.grammarTag('Tense'), 'Время');
    expect(ru.grammarTag('Something new'), 'Something new');
    expect(S.of(AppLang.en).grammarTag('Tense'), 'Tense');
  });
}
