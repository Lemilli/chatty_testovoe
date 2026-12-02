import 'package:chatty/core/models.dart';
import 'package:chatty/core/providers.dart';
import 'package:chatty/features/chat/chat_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

final _t0 = DateTime(2026, 12, 2, 20);

Message _tutor(int i, Duration at) =>
    Message(id: 't$i', role: MessageRole.tutor, text: 'Question $i?', createdAt: _t0.add(at));

Message _user(int i, Duration at, {int fixes = 0}) => Message(
  id: 'u$i',
  role: MessageRole.user,
  text: 'Answer $i',
  createdAt: _t0.add(at),
  correction: Correction(
    type: fixes == 0 ? CorrectionType.none : CorrectionType.fixed,
    correctedText: 'Answer $i',
    segments: const [],
    edits: [for (var k = 0; k < fixes; k++) const Edit(from: 'a', to: 'b', category: 'Tense', rule: '')],
  ),
);

void main() {
  test('a milestone closes on Chatty’s reply to the 5th message, then every 10th', () {
    expect(
      [
        for (var n = 1; n <= 30; n++)
          if (isMilestoneCount(n)) n,
      ],
      [5, 15, 25],
    );

    // Chatty opens; the learner answers 5 times, a minute apart; fixes 2 + 1 = 3.
    final thread = [
      _tutor(0, Duration.zero),
      for (var i = 1; i <= 5; i++) ...[
        _user(i, Duration(minutes: i * 2 - 1), fixes: i == 2 ? 2 : (i == 4 ? 1 : 0)),
        _tutor(i, Duration(minutes: i * 2)),
      ],
    ];
    final m = computeMilestones(thread);
    expect(m.keys, ['t5']);
    expect(m['t5']!.messages, 11);
    expect(m['t5']!.fixes, 3);
    expect(m['t5']!.minutes, 10);

    // The reply hasn't arrived yet → no card yet.
    expect(computeMilestones(thread.sublist(0, 10)), isEmpty);
  });

  test('long breaks count as at most 5 minutes of practice', () {
    final thread = [
      _tutor(0, Duration.zero),
      for (var i = 1; i <= 5; i++) ...[
        _user(i, Duration(days: i)), // one answer a day
        _tutor(i, Duration(days: i, minutes: 1)),
      ],
    ];
    expect(computeMilestones(thread)['t5']!.minutes, 5 * 5 + 5 * 1);
  });

  testWidgets('the 5th reply brings the “First conversation — done!” card', (tester) async {
    final api = FakeApi()
      ..user = const User(
        name: 'Alibek',
        nativeLanguage: 'ru',
        level: Level.intermediate,
        interests: ['travel'],
        settings: UserSettings(),
      );
    final container = await pumpApp(tester, api);
    await container.read(profileProvider.notifier).create(api.user!);
    await settle(tester);
    await tester.tap(find.text('Free talk'));
    await settle(tester, 15);

    const answers = [
      'I visit Turkey last summer.',
      'We swam in the sea every day.',
      'The food was great.',
      'My favorite was baklava.',
      'I want to go back next year.',
    ];
    for (var i = 0; i < answers.length; i++) {
      expect(find.text('First conversation — done!'), findsNothing, reason: 'not before the 5th reply');
      await tester.enterText(find.byType(TextField), answers[i]);
      await settle(tester, 2);
      await tester.tap(find.bySemanticsLabel('Send'));
      await settle(tester, 15);
    }

    expect(find.text('First conversation — done!'), findsOneWidget);
    expect(find.text('11 messages · 1 fix learned · 1 min'), findsOneWidget);
    expect(container.read(prefsProvider).getString(firstMilestoneKey), 't5');
  });
}
