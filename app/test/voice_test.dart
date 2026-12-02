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
Future<FakeSpeechInput> openChat(WidgetTester tester, FakeApi api, {FakeSpeechInput? speech}) async {
  speech ??= FakeSpeechInput();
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
      final input = FakeSpeechInput()
        ..permitted = false
        ..accessStatus = MicAccess.denied;
      final failures = <VoiceFailure>[];
      final rec = VoiceRecorder(input, onTranscript: (_) {}, onFailure: failures.add);
      await rec.start();
      expect(input.starts, 0);
      expect(failures, [VoiceFailure.permission]);
      rec.dispose();
    });

    test('allowed but the recognizer still can’t start → "unavailable", not a permission problem', () async {
      final input = FakeSpeechInput()..permitted = false; // access stays granted (e.g. Dictation is off)
      final failures = <VoiceFailure>[];
      final rec = VoiceRecorder(input, onTranscript: (_) {}, onFailure: failures.add);
      await rec.start();
      expect(failures, [VoiceFailure.unavailable]);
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

  group('microphone permission', () {
    Finder micOff() => find.bySemanticsLabel('Microphone is off');

    testWidgets('first tap asks; “Don’t Allow” → a gentle note, the mic shows it’s off, the next tap explains', (
      tester,
    ) async {
      final speech = FakeSpeechInput()
        ..accessStatus = MicAccess.notAsked
        ..permitted = false;
      await openChat(tester, FakeApi(), speech: speech);

      await tester.tap(mic);
      await settle(tester, 4);
      expect(speech.prompts, 1, reason: 'iOS asks on the first tap, in context');
      expect(speech.starts, 0);
      expect(find.textContaining('No problem, you can type.'), findsOneWidget);
      expect(find.text('Turn on the microphone'), findsNothing, reason: 'no lecture right after saying no');
      expect(micOff(), findsOneWidget);
      // The note floats above the composer, so the mic stays tappable while it's shown.
      final toast = find.descendant(of: find.byType(SnackBar), matching: find.byType(Material)).first;
      expect(tester.getRect(toast).bottom, lessThanOrEqualTo(tester.getRect(micOff()).top));

      await tester.tap(micOff());
      await settle(tester, 6);
      expect(speech.prompts, 1, reason: 'iOS never asks twice');
      expect(find.text('Turn on the microphone'), findsOneWidget);
      expect(find.text('Turn on Microphone and Speech Recognition.'), findsOneWidget);
      await tester.tap(find.text('Open Settings'));
      await settle(tester, 6);
      expect(speech.settingsOpened, 1);
      expect(find.text('Turn on the microphone'), findsNothing);

      // Back from Settings with both switches on.
      speech
        ..accessStatus = MicAccess.granted
        ..permitted = true;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settle(tester, 4);
      expect(find.text('The microphone is on — tap it to talk.'), findsOneWidget);
      await tester.tap(mic);
      await settle(tester, 3);
      expect(find.text('Listening…'), findsOneWidget);
    });

    testWidgets('restricted by Screen Time: explained, nothing to open, “Type instead” focuses the field', (
      tester,
    ) async {
      final speech = FakeSpeechInput()..accessStatus = MicAccess.restricted;
      await openChat(tester, FakeApi(), speech: speech);
      expect(micOff(), findsOneWidget);

      await tester.tap(micOff());
      await settle(tester, 6);
      expect(find.text('Microphone is restricted'), findsOneWidget);
      expect(find.text('Open Settings'), findsNothing);
      await tester.tap(find.text('Type instead'));
      await settle(tester, 6);
      expect(speech.starts, 0);
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.focusNode!.hasFocus, isTrue);
    });

    testWidgets('Settings shows the microphone state and leads to the same explanation', (tester) async {
      final speech = FakeSpeechInput()..accessStatus = MicAccess.denied;
      final api = FakeApi()..user = _user;
      final container = await pumpApp(tester, api, speech: speech);
      await container.read(profileProvider.notifier).create(_user);
      await settle(tester);
      await tester.tap(find.text('Settings'));
      await settle(tester, 8);
      await tester.scrollUntilVisible(find.text('Microphone'), 200, scrollable: find.byType(Scrollable).last);
      expect(find.text('Off'), findsOneWidget);

      await tester.tap(find.text('Microphone'));
      await settle(tester, 6);
      await tester.tap(find.text('Open Settings'));
      await settle(tester, 6);
      expect(speech.settingsOpened, 1);

      speech.accessStatus = MicAccess.granted;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settle(tester, 4);
      expect(find.text('On'), findsOneWidget);
    });
  });
}
