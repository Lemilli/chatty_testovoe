import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import 'core/appearance.dart';
import 'core/l10n.dart';
import 'core/providers.dart';
import 'core/theme.dart';
import 'core/widgets.dart';
import 'features/home/shell.dart';
import 'features/onboarding/onboarding.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  await initializeDateFormatting('en');
  await initializeDateFormatting('ru');

  // No registration: the device is the account.
  var deviceId = prefs.getString('device_id');
  if (deviceId == null) {
    deviceId = const Uuid().v4();
    await prefs.setString('device_id', deviceId);
  }

  var timezone = 'UTC';
  try {
    timezone = (await FlutterTimezone.getLocalTimezone()).identifier;
  } catch (_) {}

  runApp(
    ProviderScope(
      // Errors are shown to the user with an explicit "Try again"; no silent background retries.
      retry: (_, _) => null,
      overrides: [
        prefsProvider.overrideWithValue(prefs),
        sessionProvider.overrideWithValue((deviceId: deviceId, timezone: timezone)),
      ],
      child: const ChattyApp(),
    ),
  );
}

class ChattyApp extends ConsumerWidget {
  const ChattyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(appLangProvider);
    return MaterialApp(
      title: 'Chatty',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(ChattyColors.light),
      darkTheme: buildTheme(ChattyColors.dark),
      themeMode: ref.watch(appearanceProvider).mode,
      // System widgets (text selection menu, dialogs) follow the interface language too.
      locale: Locale(lang.code),
      supportedLocales: const [Locale('en'), Locale('ru')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) => L10n(strings: S.of(lang), child: child!),
      home: const RootGate(),
    );
  }
}

/// Decides between onboarding and the main app based on the stored profile.
class RootGate extends ConsumerWidget {
  const RootGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider);
    final c = context.c;
    SystemChrome.setSystemUIOverlayStyle(c.isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark);

    final Widget child = switch (profile) {
      AsyncData(value: final user?) => MainShell(key: const ValueKey('main'), user: user),
      AsyncData() => const OnboardingFlow(key: ValueKey('onboarding')),
      AsyncError(:final error) => Scaffold(
        key: const ValueKey('error'),
        body: ErrorView(message: context.s.error(error), onRetry: () => ref.read(profileProvider.notifier).retry()),
      ),
      _ => Scaffold(key: const ValueKey('loading'), backgroundColor: c.bg),
    };
    return AnimatedSwitcher(duration: const Duration(milliseconds: 300), child: child);
  }
}
