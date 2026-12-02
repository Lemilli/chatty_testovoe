// End-to-end voice test with Apple's real speech recognizer on the iOS simulator.
//
// Run it with `tool/voice_e2e.sh`: whenever the test prints `E2E_SAY_NOW:<phrase>`, the script
// speaks the phrase through the Mac speakers with `say`, and the simulator hears it through the
// Mac microphone. The backend is replaced by an in-memory fake — only the voice path is real.
import 'package:chatty/core/models.dart';
import 'package:chatty/core/providers.dart';
import 'package:chatty/core/voice.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../test/support.dart';

const _user = User(
  name: 'Alibek',
  nativeLanguage: 'ru',
  level: Level.intermediate,
  interests: ['travel'],
  settings: UserSettings(),
);

/// Pumps frames until [finder] matches or [timeout] passes.
Future<void> waitFor(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 10),
  String? what,
}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 200));
    if (finder.evaluate().isNotEmpty) return;
  }
  throw TestFailure('Timed out after ${timeout.inSeconds}s waiting for ${what ?? finder}');
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  // Each phrase is checked by one distinctive word the recognizer can't miss.
  const takes = [
    ('We had pasta with mushrooms and then we went for a walk.', 'pasta'),
    ('Last summer I visited Turkey with my family.', 'Turkey'),
    ('My favorite food is ramen from Tokyo.', 'ramen'),
  ];

  testWidgets('three real recordings in a row, with Chatty speaking in between', (tester) async {
    final api = FakeApi()..user = _user;
    final container = await pumpApp(tester, api, size: null); // real AppleSpeechInput
    await container.read(profileProvider.notifier).create(_user);
    await settle(tester);
    await tester.tap(find.text('Free talk'));
    await waitFor(tester, find.text('Play'), what: 'the chat to open');

    for (var i = 0; i < takes.length; i++) {
      final (phrase, keyword) = takes[i];

      if (i == 1) {
        // TTS and the microphone share the iOS audio session: start recording right after playback.
        await tester.tap(find.text('Play').first);
        await settle(tester, 15);
      }

      // A fresh install has no Speech Recognition permission and simctl can't grant it: iOS shows its
      // prompt on the first tap, and someone has to tap Allow once (the script says so).
      final firstAsk = i == 0 && await AppleSpeechInput().access() != MicAccess.granted;
      if (firstAsk) {
        // ignore: avoid_print
        print('E2E_ALLOW_SPEECH');
      }
      await tester.tap(find.bySemanticsLabel('Record a voice reply'));
      await waitFor(
        tester,
        find.text('Listening…'),
        timeout: Duration(seconds: firstAsk ? 90 : 10),
        what: 'take ${i + 1}: the microphone to open',
      );

      // ignore: avoid_print
      print('E2E_SAY_NOW:$phrase');
      await waitFor(
        tester,
        find.textContaining(RegExp(keyword, caseSensitive: false)),
        timeout: const Duration(seconds: 25),
        what: 'take ${i + 1}: "$keyword" in the live transcript',
      );
      await settle(tester, 15); // let the sentence finish

      await tester.tap(find.text('Done'));
      await waitFor(
        tester,
        find.textContaining('From your voice', findRichText: true),
        what: 'take ${i + 1}: the transcript to land in the message field',
      );

      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller!.text.toLowerCase(), contains(keyword.toLowerCase()), reason: 'take ${i + 1}');
      // ignore: avoid_print
      print('E2E_TAKE_OK:${i + 1}:${field.controller!.text}');

      field.controller!.clear();
      await settle(tester, 3);
    }
  });
}
