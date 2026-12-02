import 'package:chatty/core/appearance.dart';
import 'package:chatty/core/models.dart';
import 'package:chatty/core/providers.dart';
import 'package:chatty/features/chat/sheets.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

const _user = User(
  name: 'Alibek',
  nativeLanguage: 'ru',
  level: Level.intermediate,
  interests: ['travel'],
  settings: UserSettings(),
);

Future<FakeApi> _home(WidgetTester tester, {List<SavedWord> words = const []}) async {
  final api = FakeApi()
    ..user = _user
    ..words = [...words];
  final container = await pumpApp(tester, api);
  await container.read(profileProvider.notifier).create(_user);
  await settle(tester);
  return api;
}

void main() {
  testWidgets('a saved word opens its full card, with the whole sentence, and can be removed', (tester) async {
    const sentence = 'A tea ceremony sounds like a peaceful way to start the morning in Kyoto.';
    final api = await _home(
      tester,
      words: [
        SavedWord(
          id: 'w1',
          context: sentence,
          createdAt: DateTime.now(),
          card: const WordCard(
            word: 'ceremony',
            ipa: '/ˈserəməni/',
            partOfSpeech: 'noun',
            translation: 'церемония',
            definition: 'A formal event done in a fixed, traditional way.',
            example: 'The wedding ceremony was short and beautiful.',
          ),
        ),
      ],
    );
    await tester.tap(find.text('Words'));
    await settle(tester, 10);

    await tester.tap(find.textContaining('ceremony', findRichText: true).first);
    await settle(tester, 8);
    expect(find.text('A formal event done in a fixed, traditional way.'), findsOneWidget);
    expect(find.text('“The wedding ceremony was short and beautiful.”'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(WordSheet),
        matching: find.textContaining('peaceful way to start the morning in Kyoto.', findRichText: true),
      ),
      findsOneWidget,
    );
    expect(find.text('Save word'), findsNothing, reason: 'it is already saved');

    await tester.tap(find.text('Remove from Words'));
    await settle(tester, 8);
    expect(api.words, isEmpty);
    expect(find.text('No saved words yet'), findsOneWidget);
  });

  testWidgets('“What to say?” keeps the example answer hidden until asked, and it can’t be pasted', (tester) async {
    await _home(tester);
    await tester.tap(find.text('Free talk'));
    await settle(tester, 15);

    await tester.tap(find.text('What to say?'));
    await settle(tester, 8);
    expect(find.text('I visited…'), findsOneWidget);
    expect(find.text('I visited Turkey last summer. It was beautiful.'), findsNothing);

    await tester.tap(find.text('Show an example'));
    await settle(tester, 4);
    expect(find.text('I visited Turkey last summer. It was beautiful.'), findsOneWidget);
    expect(find.text('Use this'), findsNothing);
  });

  testWidgets('the stats card explains what each number means', (tester) async {
    await _home(tester);
    expect(find.text('no mistakes'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel(RegExp('^Your progress')));
    await settle(tester, 8);
    expect(find.text('Your progress'), findsWidgets);
    expect(find.textContaining('didn’t need to correct'), findsOneWidget);
    expect(find.textContaining('Send at least one message a day'), findsOneWidget);
    expect(find.byIcon(CupertinoIcons.flame_fill), findsWidgets);
  });

  testWidgets('Settings → Appearance switches the theme and remembers it; System follows the iPhone', (tester) async {
    await _home(tester);
    Brightness brightness() => Theme.of(tester.element(find.byType(Scaffold).first)).brightness;
    expect(brightness(), Brightness.light, reason: 'the test device is in light mode and the default is System');

    await tester.tap(find.text('Settings'));
    await settle(tester, 8);
    await tester.scrollUntilVisible(find.text('Appearance'), 200, scrollable: find.byType(Scrollable).last);
    expect(find.text('System'), findsOneWidget);

    await tester.tap(find.text('Appearance'));
    await settle(tester, 6);
    await tester.tap(find.text('Dark'));
    await settle(tester, 8);
    expect(brightness(), Brightness.dark);
    expect(find.text('Dark'), findsOneWidget, reason: 'the row shows the choice');

    final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
    expect(container.read(prefsProvider).getString('appearance'), 'dark');
    expect(container.read(appearanceProvider), Appearance.dark);

    // Back to System: the device is light, so the app is light again.
    await tester.tap(find.text('Appearance'));
    await settle(tester, 6);
    await tester.tap(find.text('System'));
    await settle(tester, 8);
    expect(brightness(), Brightness.light);
  });
}
