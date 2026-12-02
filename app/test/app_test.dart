import 'package:chatty/core/api.dart';
import 'package:chatty/core/models.dart';
import 'package:chatty/core/providers.dart';
import 'package:chatty/features/chat/chat_screen.dart';
import 'package:chatty/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// In-memory backend that follows docs/api.md.
class FakeApi implements ChattyApi {
  User? user;
  bool offline = false;
  int sends = 0;
  final created = <String?>[];

  static Conversation conv(String? topic) => Conversation(
        id: 'c1',
        topicId: topic,
        title: 'Travel',
        subtitle: 'Your best trip',
        lastMessagePreview: '',
        messageCount: 1,
        updatedAt: DateTime.now(),
      );

  static final opening = Message(
    id: 't0',
    role: MessageRole.tutor,
    text: 'Hi Alibek! I’m Chatty, your English practice buddy. What’s the most beautiful place you’ve ever visited?',
    createdAt: DateTime.now(),
    translation: 'Привет! Какое самое красивое место ты посетил?',
    hint: const Hint(
      question: 'What’s the most beautiful place you’ve ever visited?',
      ideas: ['Name a place', 'Say why you liked it'],
      phrases: ['I visited…', 'It was…'],
      example: 'I visited Turkey last summer. It was beautiful.',
    ),
    quickReplies: const ['Probably Istanbul!', 'I haven’t traveled much'],
  );

  @override
  Future<User?> getMe() async => user;

  @override
  Future<User> putMe(Map<String, dynamic> body) async {
    user = User.fromJson({...?user?.toJson(), ...body});
    return user!;
  }

  @override
  Future<({Conversation conversation, List<Message> messages})> createConversation(String? topicId) async {
    created.add(topicId);
    return (conversation: conv(topicId), messages: [opening]);
  }

  @override
  Future<({Conversation conversation, List<Message> messages})> getConversation(String id) async =>
      (conversation: conv('travel'), messages: [opening]);

  @override
  Future<({Message user, Message tutor})> sendMessage(String conversationId,
      {required String text, required String clientId, required String input}) async {
    sends++;
    if (offline) throw const ApiException('offline', isOffline: true);
    final perfect = !text.contains('visit Turkey');
    return (
      user: Message(
        id: 'u$sends',
        role: MessageRole.user,
        text: text,
        createdAt: DateTime.now(),
        clientId: clientId,
        input: input,
        correction: perfect
            ? Correction(type: CorrectionType.none, correctedText: text, segments: [Segment(SegmentType.equal, text)], edits: const [])
            : const Correction(
                type: CorrectionType.fixed,
                correctedText: 'I visited Turkey last summer.',
                segments: [
                  Segment(SegmentType.equal, 'I'),
                  Segment(SegmentType.del, 'visit'),
                  Segment(SegmentType.ins, 'visited'),
                  Segment(SegmentType.equal, 'Turkey last summer.'),
                ],
                edits: [Edit(from: 'visit', to: 'visited', category: 'Tense', rule: 'Прошлое лето — нужен Past Simple.')],
              ),
      ),
      tutor: Message(
        id: 't$sends',
        role: MessageRole.tutor,
        text: 'Turkey sounds amazing! Which Turkish dish did you like the most?',
        createdAt: DateTime.now(),
        translation: 'Турция звучит потрясающе!',
      ),
    );
  }

  @override
  Future<Stats> getStats() async => const Stats(streakDays: 1, wordsToday: 12, accuracy: 0.5, messagesTotal: 2);

  @override
  Future<List<Conversation>> getConversations() async => [conv('travel')];

  @override
  Future<List<SavedWord>> getWords() async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

Future<ProviderContainer> pumpApp(WidgetTester tester, FakeApi api, {Size size = const Size(393, 852)}) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(ProviderScope(
    retry: (_, _) => null,
    overrides: [
      prefsProvider.overrideWithValue(prefs),
      sessionProvider.overrideWithValue((deviceId: 'test-device', timezone: 'UTC')),
      apiProvider.overrideWithValue(api),
    ],
    child: const ChattyApp(),
  ));
  await tester.pump(const Duration(milliseconds: 500));
  return ProviderScope.containerOf(tester.element(find.byType(ChattyApp)));
}

Future<void> settle(WidgetTester tester, [int frames = 12]) async {
  // Stickers and the avatar animate forever, so pumpAndSettle would never return.
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  for (final size in const [Size(393, 852), Size(375, 667)]) {
    testWidgets('onboarding creates the profile and opens the first chat (${size.width.toInt()}×${size.height.toInt()})',
        (tester) async {
      final api = FakeApi();
      await pumpApp(tester, api, size: size);

      expect(find.text('Get started'), findsOneWidget);
      await tester.tap(find.text('Get started'));
      await settle(tester);

      // Step 1: Continue is disabled until there's a name.
      await tester.enterText(find.byType(TextField), 'Alibek');
      await settle(tester, 3);
      await tester.tap(find.text('Continue'));
      await settle(tester);

      // Step 2: level.
      expect(find.text('What’s your English level?'), findsOneWidget);
      await tester.tap(find.text('Intermediate'));
      await settle(tester, 3);
      await tester.tap(find.text('Continue'));
      await settle(tester);

      // Step 3: interests.
      await tester.tap(find.text('Travel'));
      await settle(tester, 3);
      expect(find.text('1 selected'), findsOneWidget);
      await tester.tap(find.text('Start my first conversation'));
      await settle(tester, 20);

      expect(api.user?.name, 'Alibek');
      expect(api.user?.level, Level.intermediate);
      expect(api.user?.nativeLanguage, 'ru');
      expect(api.created, ['travel']);
      expect(find.byType(ChatScreen), findsOneWidget);
      expect(find.textContaining('your English practice buddy'), findsOneWidget);
      expect(find.text('Probably Istanbul!'), findsOneWidget);
    });
  }

  testWidgets('sending shows inline corrections, Explain sheet and Perfect', (tester) async {
    final api = FakeApi()
      ..user = const User(name: 'Alibek', nativeLanguage: 'ru', level: Level.intermediate, interests: ['travel'], settings: UserSettings());
    final container = await pumpApp(tester, api);
    await container.read(profileProvider.notifier).create(api.user!);
    await settle(tester);

    await tester.tap(find.text('Free talk'));
    await settle(tester, 15);

    await tester.enterText(find.byType(TextField), 'I visit Turkey last summer.');
    await settle(tester, 2);
    await tester.tap(find.bySemanticsLabel('Send'));
    await settle(tester, 15);

    expect(find.textContaining('visited', findRichText: true), findsWidgets);
    expect(find.text('Explain'), findsOneWidget);
    await tester.tap(find.text('Explain'));
    await settle(tester, 10);
    expect(find.text('Explanation'), findsOneWidget);
    expect(find.text('Tense'), findsOneWidget);
    expect(find.text('Прошлое лето — нужен Past Simple.'), findsOneWidget);
    await tester.tap(find.text('Got it'));
    await settle(tester, 10);

    await tester.enterText(find.byType(TextField), 'My favorite was baklava.');
    await settle(tester, 2);
    await tester.tap(find.bySemanticsLabel('Send'));
    await settle(tester, 15);
    expect(find.text('Perfect'), findsOneWidget);
  });

  testWidgets('offline send shows the banner and Retry delivers the same message', (tester) async {
    final api = FakeApi()
      ..user = const User(name: 'Alibek', nativeLanguage: 'ru', level: Level.intermediate, interests: ['travel'], settings: UserSettings());
    final container = await pumpApp(tester, api);
    await container.read(profileProvider.notifier).create(api.user!);
    await settle(tester);
    await tester.tap(find.text('Free talk'));
    await settle(tester, 15);

    api.offline = true;
    await tester.enterText(find.byType(TextField), 'My favorite was baklava.');
    await settle(tester, 2);
    await tester.tap(find.bySemanticsLabel('Send'));
    await settle(tester, 10);
    expect(find.text('Not sent'), findsOneWidget);
    expect(find.textContaining('You’re offline', findRichText: true), findsOneWidget);

    api.offline = false;
    await tester.tap(find.text('Retry'));
    await settle(tester, 15);
    expect(find.text('Not sent'), findsNothing);
    expect(find.text('Perfect'), findsOneWidget);
    expect(api.sends, 2);
  });
}
