import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/catalog.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../shared/pickers.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key, required this.user});
  final User user;

  Future<void> _save(BuildContext context, WidgetRef ref, User updated, Map<String, dynamic> body) async {
    try {
      await ref.read(profileProvider.notifier).patch(updated, body);
    } catch (e) {
      if (context.mounted) showToast(context, 'Couldn’t save: $e');
    }
  }

  Future<void> _reset(BuildContext context, WidgetRef ref) async {
    final ok = await showCupertinoDialog<bool>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: const Text('Reset all progress?'),
        content: const Text(
            'This deletes your conversations, saved words and streak. Your name and level stay. This can’t be undone.'),
        actions: [
          CupertinoDialogAction(isDefaultAction: true, onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          CupertinoDialogAction(isDestructiveAction: true, onPressed: () => Navigator.pop(context, true), child: const Text('Reset progress')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(apiProvider).resetProgress();
      ref.invalidate(conversationsProvider);
      ref.invalidate(statsProvider);
      ref.invalidate(wordsProvider);
      if (context.mounted) showToast(context, 'Progress reset. Fresh start!');
    } catch (e) {
      if (context.mounted) showToast(context, '$e');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final s = user.settings;
    final interests = user.interests.map((id) => topicById(id).title).toList();
    final interestsLabel = interests.isEmpty
        ? 'None'
        : interests.length <= 2
            ? interests.join(', ')
            : '${interests.take(2).join(', ')} +${interests.length - 2}';

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: EdgeInsets.fromLTRB(16, 12, 16, 60 + MediaQuery.of(context).padding.bottom),
        children: [
          Text('Settings', style: T.largeTitle),
          const SizedBox(height: 20),
          const SectionLabel('Profile'),
          GroupedList(children: [
            ListRow(
              icon: CupertinoIcons.person,
              title: 'Name',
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
              icon: CupertinoIcons.globe,
              title: 'Native language',
              value: languageByCode(user.nativeLanguage).name,
              chevron: true,
              onTap: () async {
                final code = await pickLanguage(context, selected: user.nativeLanguage);
                if (code != null && code != user.nativeLanguage && context.mounted) {
                  await _save(context, ref, user.copyWith(nativeLanguage: code), {'native_language': code});
                }
              },
            ),
          ]),
          const SizedBox(height: 24),
          const SectionLabel('Learning'),
          GroupedList(children: [
            ListRow(
              icon: CupertinoIcons.chart_bar_alt_fill,
              title: 'Level',
              value: '${user.level.title} · ${user.level.cefr}',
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
              title: 'Interests',
              value: interestsLabel,
              chevron: true,
              onTap: () async {
                final picked = await pickInterests(context, selected: user.interests);
                if (picked != null && context.mounted) {
                  await _save(context, ref, user.copyWith(interests: picked), {'interests': picked});
                }
              },
            ),
          ]),
          const SizedBox(height: 24),
          const SectionLabel('Voice'),
          GroupedList(children: [
            ListRow(
              icon: CupertinoIcons.speaker_2_fill,
              title: 'Auto-play replies',
              trailing: CupertinoSwitch(
                value: s.autoplay,
                activeTrackColor: c.accent,
                onChanged: (v) => _save(context, ref, user.copyWith(settings: s.copyWith(autoplay: v)),
                    {'settings': s.copyWith(autoplay: v).toJson()}),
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
                        decoration: BoxDecoration(color: c.accent.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
                        child: Icon(CupertinoIcons.speedometer, size: 17, color: c.accent),
                      ),
                      const SizedBox(width: 12),
                      Text('Speech speed', style: T.body.copyWith(height: 22 / 17)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: CupertinoSlidingSegmentedControl<SpeechRate>(
                      groupValue: s.speechRate,
                      backgroundColor: c.fill,
                      thumbColor: c.surface,
                      children: {
                        for (final r in SpeechRate.values)
                          r: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Text(r.title,
                                style: T.subhead.copyWith(
                                    color: c.text, fontWeight: r == s.speechRate ? FontWeight.w600 : FontWeight.w400)),
                          ),
                      },
                      onValueChanged: (r) {
                        if (r == null) return;
                        _save(context, ref, user.copyWith(settings: s.copyWith(speechRate: r)),
                            {'settings': s.copyWith(speechRate: r).toJson()});
                      },
                    ),
                  ),
                ],
              ),
            ),
          ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              s.autoplay ? 'Chatty reads each reply aloud as soon as it arrives.' : 'Tap Play under a reply to hear it.',
              style: T.footnote.copyWith(color: c.text3),
            ),
          ),
          const SizedBox(height: 24),
          const SectionLabel('Data'),
          GroupedList(children: [
            ListRow(
              icon: CupertinoIcons.arrow_counterclockwise,
              iconColor: c.danger,
              title: 'Reset progress',
              titleColor: c.danger,
              onTap: () => _reset(context, ref),
            ),
          ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text('Deletes conversations, saved words and your streak.', style: T.footnote.copyWith(color: c.text3)),
          ),
          const SizedBox(height: 24),
          const SectionLabel('About'),
          GroupedList(children: [
            ListRow(
              icon: CupertinoIcons.info,
              title: 'About Chatty',
              value: 'Version 1.0',
              onTap: () => showAboutDialog(
                context: context,
                applicationName: 'Chatty',
                applicationVersion: '1.0',
                applicationIcon: Image.asset('assets/images/avatar.png', width: 48, height: 48),
                children: const [Text('Practice English by chatting with Chatty, your AI tutor. Test assignment build.')],
              ),
            ),
          ]),
        ],
      ),
    );
  }
}
