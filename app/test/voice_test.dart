import 'package:chatty/core/models.dart';
import 'package:chatty/core/providers.dart';
import 'package:chatty/core/voice.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

const _user = User(
  name: 'Alibek',
  nativeLanguage: 'ru',
  level: Level.intermediate,
  interests: ['travel'],
  settings: UserSettings(),
);

/// Opens a free-talk chat with the scripted recognizer installed.
Future<FakeSpeechInput> openChat(WidgetTester tester, FakeApi api) async {
  final speech = FakeSpeechInput();
  api.user = _user;
  final container = await pumpApp(tester, api, speech: speech);
  await container.read(profileProvider.notifier).create(_user);
  await settle(tester);
  await tester.tap(find.text('Free talk'));
  await settle(tester, 15);
  return speech;
}

Finder get mic => find.bySemanticsLabel('Record a voice reply');

void main() {
  group('VoiceRecorder state machine', () {
    test('ignores late events from a cancelled recording', () async {
      final input = FakeSpeechInput();
      final heard = <String>[];
      final failures = <VoiceFailure>[];
      final rec = VoiceRecorder(input, onTranscript: heard.add, onFailure: failures.add);

      await rec.start();
      expect(rec.phase, RecordingPhase.listening);
      input.emit(const VoiceText('first take'));
      rec.cancel();
      await Future<void>.delayed(Duration.zero); // the cancelled session's VoiceDone arrives now

      expect(rec.phase, RecordingPhase.idle);
      expect(heard, isEmpty);
      expect(failures, isEmpty);

      await rec.start();
      input.emit(const VoiceText('second take'));
      input.finalText = 'second take';
      await rec.done();
      expect(heard, ['second take']);
      rec.dispose();
    });

    test('reports "busy" when the microphone never opens', () async {
      final input = FakeSpeechInput()..onStart = const [VoiceError(VoiceFailure.busy), VoiceDone()];
      final failures = <VoiceFailure>[];
      final rec = VoiceRecorder(input, onTranscript: (_) {}, onFailure: failures.add);
      await rec.start();
      expect(rec.phase, RecordingPhase.idle);
      expect(failures, [VoiceFailure.busy]);
      rec.dispose();
    });

    test('silence after speaking finishes the recording instead of failing', () async {
      final input = FakeSpeechInput();
      final heard = <String>[];
      final rec = VoiceRecorder(input, onTranscript: heard.add, onFailure: (_) => fail('no failure expected'));
      await rec.start();
      input.emit(const VoiceText('I like ramen'));
      input.emit(const VoiceError(VoiceFailure.noSpeech));
      expect(heard, ['I like ramen']);
      expect(rec.phase, RecordingPhase.idle);
      rec.dispose();
    });

    test('permission denied never starts the recognizer', () async {
      final input = FakeSpeechInput()..permitted = false;
      final failures = <VoiceFailure>[];
      final rec = VoiceRecorder(input, onTranscript: (_) {}, onFailure: failures.add);
      await rec.start();
      expect(input.starts, 0);
      expect(failures, [VoiceFailure.permission]);
      rec.dispose();
    });
  });

  testWidgets('dictate → Done → text lands in the field → sent as a voice message', (tester) async {
    final api = FakeApi();
    final speech = await openChat(tester, api);

    await tester.tap(mic);
    await settle(tester, 3);
    expect(find.text('Listening…'), findsOneWidget);

    speech.emit(const VoiceText('I visit Turkey'));
    await settle(tester, 2);
    expect(find.text('I visit Turkey'), findsOneWidget);

    speech.finalText = 'I visit Turkey last summer.';
    await tester.tap(find.text('Done'));
    await settle(tester, 5);

    expect(find.text('Listening…'), findsNothing);
    expect(find.textContaining('From your voice', findRichText: true), findsOneWidget);
    expect(find.widgetWithText(TextField, 'I visit Turkey last summer.'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Send'));
    await settle(tester, 15);
    expect(api.sends, 1);
    expect(api.lastInput, 'voice');
    expect(find.text('Explain'), findsOneWidget);
  });

  testWidgets('three recordings in a row each start a fresh session', (tester) async {
    final api = FakeApi();
    final speech = await openChat(tester, api);

    for (var i = 1; i <= 3; i++) {
      await tester.tap(mic);
      await settle(tester, 2);
      expect(find.text('Listening…'), findsOneWidget, reason: 'recording #$i should be listening');
      speech.emit(VoiceText('take $i'));
      await tester.tap(find.bySemanticsLabel('Cancel recording'));
      await settle(tester, 2);
      expect(find.text('Listening…'), findsNothing);
    }
    expect(speech.starts, 3);
    expect(speech.cancels, 3);
  });

  testWidgets('a microphone that never opens shows a message instead of a fake recording', (tester) async {
    final api = FakeApi();
    final speech = await openChat(tester, api);
    speech.onStart = const [VoiceError(VoiceFailure.busy, 'did_not_start'), VoiceDone()];

    await tester.tap(mic);
    await settle(tester, 3);
    expect(find.text('Listening…'), findsNothing);
    expect(find.textContaining('microphone didn’t start'), findsOneWidget);
  });

  testWidgets('the recognizer stopping on its own still delivers the text', (tester) async {
    final api = FakeApi();
    final speech = await openChat(tester, api);

    await tester.tap(mic);
    await settle(tester, 2);
    speech.emit(const VoiceText('My favorite was baklava', isFinal: true));
    speech.emit(const VoiceDone());
    await settle(tester, 3);

    expect(find.text('Listening…'), findsNothing);
    expect(find.widgetWithText(TextField, 'My favorite was baklava'), findsOneWidget);
  });
}
