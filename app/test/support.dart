import 'dart:async';

import 'package:chatty/core/api.dart';
import 'package:chatty/core/models.dart';
import 'package:chatty/core/providers.dart';
import 'package:chatty/core/voice.dart';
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
  String? lastInput;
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
  Future<({Message user, Message tutor})> sendMessage(
    String conversationId, {
    required String text,
    required String clientId,
    required String input,
  }) async {
    sends++;
    lastInput = input;
    if (offline) throw const ApiException('offline', kind: ApiErrorKind.offline);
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
            ? Correction(
                type: CorrectionType.none,
                correctedText: text,
                segments: [Segment(SegmentType.equal, text)],
                edits: const [],
              )
            : const Correction(
                type: CorrectionType.fixed,
                correctedText: 'I visited Turkey last summer.',
                segments: [
                  Segment(SegmentType.equal, 'I'),
                  Segment(SegmentType.del, 'visit'),
                  Segment(SegmentType.ins, 'visited'),
                  Segment(SegmentType.equal, 'Turkey last summer.'),
                ],
                edits: [
                  Edit(from: 'visit', to: 'visited', category: 'Tense', rule: 'Прошлое лето — нужен Past Simple.'),
                ],
                followUpSuggestions: ['Когда говорить visited?', 'Ещё примеры Past Simple'],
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

  int followUps = 0;
  bool followUpFails = false;

  @override
  Future<FollowUp> askFollowUp(String messageId, String question) async {
    followUps++;
    if (followUpFails) {
      throw const ApiException('ai unavailable', kind: ApiErrorKind.ai, code: 'ai_unavailable', status: 502);
    }
    return FollowUp(
      question: question,
      answer: 'Ответ $followUps: прошлое лето закончилось.',
      createdAt: DateTime.now(),
    );
  }

  @override
  Future<Stats> getStats() async => const Stats(streakDays: 1, wordsToday: 12, accuracy: 0.5, messagesTotal: 2);

  @override
  Future<List<Conversation>> getConversations() async => [conv('travel')];

  List<SavedWord> words = [];

  @override
  Future<List<SavedWord>> getWords() async => [...words];

  @override
  Future<void> deleteWord(String id) async => words.removeWhere((w) => w.id == id);

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

Future<ProviderContainer> pumpApp(
  WidgetTester tester,
  FakeApi api, {
  Size? size = const Size(393, 852),
  SpeechInput? speech,
}) async {
  // On a real simulator (integration tests) keep the device's own screen size.
  if (size != null) {
    tester.view.physicalSize = size * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        prefsProvider.overrideWithValue(prefs),
        sessionProvider.overrideWithValue((deviceId: 'test-device', timezone: 'UTC')),
        apiProvider.overrideWithValue(api),
        if (speech != null) speechInputProvider.overrideWithValue(speech),
      ],
      child: const ChattyApp(),
    ),
  );
  await tester.pump(const Duration(milliseconds: 500));
  return ProviderScope.containerOf(tester.element(find.byType(ChattyApp)));
}

Future<void> settle(WidgetTester tester, [int frames = 12]) async {
  // Stickers and the avatar animate forever, so pumpAndSettle would never return.
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Scripted speech recognizer: the test decides when the mic opens, what is heard and when it stops.
class FakeSpeechInput implements SpeechInput {
  bool permitted = true;
  int starts = 0, stops = 0, cancels = 0;
  bool active = false;
  String finalText = '';
  void Function(VoiceEvent)? _sink;

  /// Emitted right after start() — by default the mic opens immediately.
  List<VoiceEvent> onStart = const [VoiceListening()];

  /// What iOS would report. Answering the prompt (ensureReady while [MicAccess.notAsked]) moves it
  /// to granted or denied depending on [permitted].
  MicAccess accessStatus = MicAccess.granted;
  int settingsOpened = 0;
  int prompts = 0;

  @override
  Future<MicAccess> access() async => accessStatus;

  @override
  Future<void> openSettings() async => settingsOpened++;

  @override
  Future<bool> ensureReady() async {
    if (accessStatus == MicAccess.notAsked) {
      prompts++;
      accessStatus = permitted ? MicAccess.granted : MicAccess.denied;
    }
    return accessStatus == MicAccess.granted && permitted;
  }

  @override
  Future<void> start(void Function(VoiceEvent) onEvent) async {
    if (active) throw StateError('start() while a session is still active');
    starts++;
    active = true;
    _sink = onEvent;
    for (final e in onStart) {
      onEvent(e);
    }
  }

  void emit(VoiceEvent e) => _sink?.call(e);

  @override
  Future<void> stop() async {
    stops++;
    active = false;
    scheduleMicrotask(() {
      if (finalText.isNotEmpty) emit(VoiceText(finalText, isFinal: true));
      emit(const VoiceDone());
    });
  }

  @override
  Future<void> cancel() async {
    cancels++;
    active = false;
    scheduleMicrotask(() => emit(const VoiceDone()));
  }
}
