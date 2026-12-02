import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/appearance.dart';
import '../../core/catalog.dart';
import '../../core/l10n.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../core/voice.dart';
import '../../core/widgets.dart';
import '../shared/mic_access.dart';
import '../shared/pickers.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key, required this.user});
  final User user;

  Future<void> _save(BuildContext context, WidgetRef ref, User updated, Map<String, dynamic> body) async {
    try {
      await ref.read(profileProvider.notifier).patch(updated, body);
    } catch (e) {
      if (context.mounted) showToast(context, context.s.couldntSave(context.s.error(e)));
    }
  }

  Future<void> _reset(BuildContext context, WidgetRef ref) async {
    final s = context.s;
    final ok = await showCupertinoDialog<bool>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: Text(s.resetTitle),
        content: Text(s.resetBody),
        actions: [
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(context, false),
            child: Text(s.cancel),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(context, true),
            child: Text(s.resetProgress),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(apiProvider).resetProgress();
      await ref.read(prefsProvider).remove(firstMilestoneKey);
      ref.invalidate(conversationsProvider);
      ref.invalidate(statsProvider);
      ref.invalidate(wordsProvider);
      if (context.mounted) showToast(context, s.resetDone);
    } catch (e) {
      if (context.mounted) showToast(context, s.error(e));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final l = context.s;
    final lang = ref.watch(appLangProvider);
    final appearance = ref.watch(appearanceProvider);
    final s = user.settings;
    final interests = user.interests.map(l.topicTitle).toList();
    final interestsLabel = interests.isEmpty
        ? l.none
        : interests.length <= 2
        ? interests.join(', ')
        : '${interests.take(2).join(', ')} +${interests.length - 2}';

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: EdgeInsets.fromLTRB(16, 12, 16, 60 + MediaQuery.of(context).padding.bottom),
        children: [
          Text(l.settings, style: T.largeTitle),
          const SizedBox(height: 20),
          SectionLabel(l.profile),
          GroupedList(
            children: [
              ListRow(
                icon: CupertinoIcons.person,
                title: l.name,
                value: user.name,
                chevron: true,
                onTap: () async {
                  final name = await editName(context, initial: user.name);
                  if (name != null && name != user.name && context.mounted) {
                    await _save(context, ref, user.copyWith(name: name), {'name': name});
                  }
                },
              ),
              ListRow(
                icon: CupertinoIcons.textformat,
                title: l.appLanguage,
                value: lang.nativeName,
                chevron: true,
                onTap: () async {
                  final picked = await pickAppLanguage(context, selected: lang);
                  if (picked != null) ref.read(appLangProvider.notifier).set(picked);
                },
              ),
              ListRow(
                icon: CupertinoIcons.circle_lefthalf_fill,
                title: l.appearance,
                value: l.appearanceName(appearance),
                chevron: true,
                onTap: () async {
                  final picked = await pickOne<Appearance>(
                    context,
                    title: l.appearance,
                    options: [for (final a in Appearance.values) (a, l.appearanceName(a))],
                    selected: appearance,
                  );
                  if (picked != null) ref.read(appearanceProvider.notifier).set(picked);
                },
              ),
              ListRow(
                icon: CupertinoIcons.globe,
                title: l.explanationsLanguage,
                value: languageByCode(user.nativeLanguage).nativeName,
                chevron: true,
                onTap: () async {
                  final code = await pickLanguage(context, selected: user.nativeLanguage);
                  if (code != null && code != user.nativeLanguage && context.mounted) {
                    await _save(context, ref, user.copyWith(nativeLanguage: code), {'native_language': code});
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 24),
          SectionLabel(l.learning),
          GroupedList(
            children: [
              ListRow(
                icon: CupertinoIcons.chart_bar_alt_fill,
                title: l.level,
                value: '${l.levelTitle_(user.level)} · ${user.level.cefr}',
                chevron: true,
                onTap: () async {
                  final level = await pickLevel(context, selected: user.level);
                  if (level != null && level != user.level && context.mounted) {
                    await _save(context, ref, user.copyWith(level: level), {'level': level.id});
                  }
                },
              ),
              ListRow(
                icon: CupertinoIcons.heart,
                title: l.interests,
                value: interestsLabel,
                chevron: true,
                onTap: () async {
                  final picked = await pickInterests(context, selected: user.interests);
                  if (picked != null && context.mounted) {
                    await _save(context, ref, user.copyWith(interests: picked), {'interests': picked});
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 24),
          SectionLabel(l.voice),
          GroupedList(
            children: [
              const _MicRow(),
              ListRow(
                icon: CupertinoIcons.speaker_2_fill,
                title: l.autoplay,
                trailing: CupertinoSwitch(
                  value: s.autoplay,
                  activeTrackColor: c.accent,
                  onChanged: (v) => _save(context, ref, user.copyWith(settings: s.copyWith(autoplay: v)), {
                    'settings': s.copyWith(autoplay: v).toJson(),
                  }),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: c.accent.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(CupertinoIcons.speedometer, size: 17, color: c.accent),
                        ),
                        const SizedBox(width: 12),
                        Text(l.speechSpeed, style: T.body.copyWith(height: 22 / 17)),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: CupertinoSlidingSegmentedControl<SpeechRate>(
                        groupValue: s.speechRate,
                        backgroundColor: c.fill,
                        thumbColor: c.segmentThumb,
                        children: {
                          for (final r in SpeechRate.values)
                            r: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Text(
                                l.speechRate(r),
                                style: T.subhead.copyWith(
                                  color: c.text,
                                  fontWeight: r == s.speechRate ? FontWeight.w600 : FontWeight.w400,
                                ),
                              ),
                            ),
                        },
                        onValueChanged: (r) {
                          if (r == null) return;
                          _save(context, ref, user.copyWith(settings: s.copyWith(speechRate: r)), {
                            'settings': s.copyWith(speechRate: r).toJson(),
                          });
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(s.autoplay ? l.autoplayOn : l.autoplayOff, style: T.footnote.copyWith(color: c.text3)),
          ),
          const SizedBox(height: 24),
          SectionLabel(l.data),
          GroupedList(
            children: [
              ListRow(
                icon: CupertinoIcons.arrow_counterclockwise,
                iconColor: c.danger,
                title: l.resetProgress,
                titleColor: c.danger,
                onTap: () => _reset(context, ref),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(l.resetProgressHint, style: T.footnote.copyWith(color: c.text3)),
          ),
          const SizedBox(height: 24),
          SectionLabel(l.about),
          GroupedList(
            children: [
              ListRow(
                icon: CupertinoIcons.info,
                title: l.aboutChatty,
                value: l.version,
                onTap: () => showAboutDialog(
                  context: context,
                  applicationName: 'Chatty',
                  applicationVersion: '1.0',
                  applicationIcon: Image.asset('assets/images/avatar.png', width: 48, height: 48),
                  children: [Text(l.aboutText)],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Microphone + speech recognition status, kept current when the learner comes back from iOS Settings.
/// Not set up → asks iOS now; off or restricted → explains how to turn it on; on → opens Settings.
class _MicRow extends ConsumerStatefulWidget {
  const _MicRow();

  @override
  ConsumerState<_MicRow> createState() => _MicRowState();
}

class _MicRowState extends ConsumerState<_MicRow> with WidgetsBindingObserver {
  late final SpeechInput _input = ref.read(speechInputProvider);
  MicAccess? _access;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final a = await _input.access();
    if (mounted) setState(() => _access = a);
  }

  Future<void> _onTap() async {
    switch (_access) {
      case MicAccess.notAsked:
        await _input.ensureReady();
        await _refresh();
      case MicAccess.denied || MicAccess.restricted:
        await showMicAccessSheet(context, access: _access!, input: _input);
      case MicAccess.granted || null:
        await _input.openSettings();
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = _access;
    return ListRow(
      icon: a == MicAccess.denied || a == MicAccess.restricted
          ? CupertinoIcons.mic_slash_fill
          : CupertinoIcons.mic_fill,
      title: context.s.microphone,
      value: a == null ? '' : context.s.micStatus(a),
      chevron: true,
      onTap: _onTap,
    );
  }
}
