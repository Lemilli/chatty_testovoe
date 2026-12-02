import 'package:chatty/core/models.dart';
import 'package:chatty/core/providers.dart';
import 'package:chatty/features/chat/chat_screen.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  for (final size in const [Size(393, 852), Size(375, 667)]) {
    testWidgets(
      'onboarding creates the profile and opens the first chat (${size.width.toInt()}×${size.height.toInt()})',
      (tester) async {
        final api = FakeApi();
        await pumpApp(tester, api, size: size);

        expect(find.text('Get started'), findsOneWidget);
        await tester.tap(find.text('Get started'));
        await settle(tester);

        // Step 1: Continue is disabled until there's a name.
        await tester.enterText(find.byType(TextField), 'Alibek');
        await settle(tester, 3);
        // Explanations default to the interface language (English here); the learner picks Russian.
        await tester.tap(find.text('Русский'));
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
      },
    );
  }

  testWidgets('sending shows inline corrections, Explain sheet and Perfect', (tester) async {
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

  testWidgets('the Welcome screen switches the interface to Russian and remembers it', (tester) async {
    final container = await pumpApp(tester, FakeApi());
    expect(find.text('Get started'), findsOneWidget);

    await tester.tap(find.text('RU'));
    await settle(tester, 5);
    expect(find.text('Начать'), findsOneWidget);
    expect(container.read(prefsProvider).getString('ui_lang'), 'ru');

    await tester.tap(find.text('Начать'));
    await settle(tester);
    expect(find.text('Как вас зовут?'), findsOneWidget);
    // Explanations default to the interface language.
    expect(find.byIcon(CupertinoIcons.checkmark_alt), findsOneWidget);
  });
}
