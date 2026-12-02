import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'providers.dart';

/// Light or dark theme. By default the app follows the iPhone's own setting.
enum Appearance {
  system(ThemeMode.system),
  light(ThemeMode.light),
  dark(ThemeMode.dark);

  const Appearance(this.mode);
  final ThemeMode mode;

  static Appearance fromName(String? name) =>
      Appearance.values.firstWhere((a) => a.name == name, orElse: () => Appearance.system);
}

/// Remembered on the device, like the interface language.
class AppearanceNotifier extends Notifier<Appearance> {
  static const _key = 'appearance';

  @override
  Appearance build() => Appearance.fromName(ref.read(prefsProvider).getString(_key));

  void set(Appearance value) {
    ref.read(prefsProvider).setString(_key, value.name);
    state = value;
  }
}

final appearanceProvider = NotifierProvider<AppearanceNotifier, Appearance>(AppearanceNotifier.new);
