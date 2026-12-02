import 'dart:ui';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/catalog.dart';
import '../../core/l10n.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'shell.dart';

String timeAgo(S s, DateTime t) {
  final now = DateTime.now();
  final diff = now.difference(t);
  if (diff.inMinutes < 1) return s.justNow;
  if (diff.inMinutes < 60) return s.minutesAgo(diff.inMinutes);
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(t.year, t.month, t.day);
  if (day == today) return DateFormat.jm(s.localeName).format(t);
  final days = calendarDaysBetween(day, today);
  if (days == 1) return s.yesterday;
  if (days < 7) return s.dateFormat('EEE').format(t);
  return DateFormat.MMMd(s.localeName).format(t);
}

/// "Travel · your best trip" (or "Free talk").
String topicLine(S s, String? topicId) {
  if (topicId == null || !topics.any((t) => t.id == topicId)) return s.freeTalk;
  final sub = s.topicSubtitle(topicId);
  return '${s.topicTitle(topicId)} · ${sub[0].toLowerCase()}${sub.substring(1)}';
}

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key, required this.user});
  final User user;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final conversations = ref.watch(conversationsProvider);
    final stats = ref.watch(statsProvider);
    final now = DateTime.now();
    final list = conversations.value ?? const <Conversation>[];

    return Stack(
      children: [
        _scroll(context, ref, list, conversations, stats, now),
        // Scrolled content slides under a frosted strip, not under the clock and battery.
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: MediaQuery.paddingOf(context).top,
          child: ClipRect(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
              child: ColoredBox(color: c.bar),
            ),
          ),
        ),
      ],
    );
  }

  Widget _scroll(
    BuildContext context,
    WidgetRef ref,
    List<Conversation> list,
    AsyncValue<List<Conversation>> conversations,
    AsyncValue<Stats> stats,
    DateTime now,
  ) {
    final c = context.c;
    final s = context.s;
    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
      slivers: [
        CupertinoSliverRefreshControl(
          onRefresh: () async {
            ref.invalidate(statsProvider);
            ref.invalidate(conversationsProvider);
            await ref.read(conversationsProvider.future).catchError((_) => <Conversation>[]);
          },
        ),
        SliverSafeArea(
          bottom: false,
          sliver: SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            sliver: SliverList.list(
              children: [
                Text(
                  DateFormat.MMMMEEEEd(s.localeName).format(now).toUpperCase(),
                  style: T.footnote.copyWith(color: c.text3, fontWeight: FontWeight.w600, letterSpacing: 0.3),
                ),
                const SizedBox(height: 2),
                // Large titles grow less than body text (as in iOS), so a long name on an iPhone SE
                // with big Dynamic Type wraps at its hyphen instead of breaking mid-word.
                Text(
                  '${s.greeting(now)}, ${user.name}',
                  style: T.largeTitle.copyWith(fontSize: 32, height: 38 / 32, letterSpacing: -0.6),
                  textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.2),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 16),
                _StatsCard(stats: stats.value),
                if (conversations.hasError && list.isEmpty) ...[
                  const SizedBox(height: 16),
                  _InlineError(
                    message: s.couldntLoadConversations,
                    onRetry: () => ref.invalidate(conversationsProvider),
                  ),
                ],
                if (list.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  Text(s.continueSection, style: T.title3),
                  const SizedBox(height: 10),
                  _ConversationCard(
                    conversation: list.first,
                    onTap: () => openChat(context, ref, conversationId: list.first.id),
                  ),
                ],
                const SizedBox(height: 12),
                _FreeTalkButton(onTap: () => openChat(context, ref, topicId: null)),
                const SizedBox(height: 28),
                Row(
                  children: [
                    Expanded(child: Text(s.topicsSection, style: T.title3)),
                    Icon(CupertinoIcons.sparkles, size: 13, color: c.text3),
                    const SizedBox(width: 4),
                    Text(s.chattyStartsTheChat, style: T.footnote.copyWith(color: c.text3)),
                  ],
                ),
                const SizedBox(height: 10),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverGrid.builder(
            itemCount: topics.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              // Grows with Dynamic Type so two lines of subtitle still fit.
              mainAxisExtent: MediaQuery.textScalerOf(context).scale(108).clamp(108, 160),
            ),
            itemBuilder: (context, i) => _TopicTile(
              topic: topics[i],
              highlighted: user.interests.contains(topics[i].id),
              onTap: () => openChat(context, ref, topicId: topics[i].id),
            ),
          ),
        ),
        if (list.length > 1)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 28, 16, 0),
            sliver: SliverList.list(
              children: [
                Text(s.recentConversations, style: T.title3),
                const SizedBox(height: 10),
                for (final conv in list.skip(1))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Dismissible(
                      key: ValueKey(conv.id),
                      direction: DismissDirection.endToStart,
                      background: Container(
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 22),
                        decoration: BoxDecoration(color: c.danger, borderRadius: BorderRadius.circular(R.card)),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(CupertinoIcons.trash, color: Colors.white, size: 20),
                            const SizedBox(height: 2),
                            Text(
                              s.delete,
                              style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                      onDismissed: (_) async {
                        try {
                          await ref.read(conversationsProvider.notifier).remove(conv.id);
                          ref.invalidate(statsProvider);
                        } catch (e) {
                          if (context.mounted) showToast(context, s.error(e));
                        }
                      },
                      child: _ConversationCard(
                        conversation: conv,
                        compact: true,
                        onTap: () => openChat(context, ref, conversationId: conv.id),
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    s.swipeToDelete,
                    textAlign: TextAlign.center,
                    style: T.footnote.copyWith(color: c.text3),
                  ),
                ),
              ],
            ),
          ),
        SliverToBoxAdapter(child: SizedBox(height: 40 + MediaQuery.of(context).padding.bottom + 54)),
      ],
    );
  }
}

class _StatsCard extends StatelessWidget {
  const _StatsCard({required this.stats});
  final Stats? stats;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final l = context.s;
    final s = stats;
    // Cells are ~87 pt wide on an iPhone SE: big numbers or large Dynamic Type shrink to fit.
    Widget cell(String value, String label, {IconData? icon}) => Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3), // labels never touch each other
        child: Column(
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[Icon(icon, size: 16, color: c.accent), const SizedBox(width: 3)],
                  Text(value, style: T.title2.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
                ],
              ),
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(label, style: T.footnote.copyWith(color: c.text2, fontSize: 12), maxLines: 1),
            ),
          ],
        ),
      ),
    );
    Widget divider() => Container(width: 0.5, height: 32, color: c.sep);
    return Semantics(
      button: true,
      label: l.yourProgress,
      child: GestureDetector(
        onTap: () => showChattySheet(context, builder: (_) => _ProgressSheet(stats: s)),
        child: Stack(
          children: [
            CardBox(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 10),
              child: Row(
                children: [
                  const Sticker('love', size: 64, semanticLabel: 'Chatty holding a heart'),
                  cell(
                    s == null ? '—' : '${s.streakDays}',
                    l.dayStreak(s?.streakDays ?? 5),
                    icon: CupertinoIcons.flame_fill,
                  ),
                  divider(),
                  cell(s == null ? '—' : '${s.wordsToday}', l.wordsToday(s?.wordsToday ?? 5)),
                  divider(),
                  cell(_accuracy(s), l.accuracy),
                ],
              ),
            ),
            // Tells that the numbers can be tapped for an explanation.
            Positioned(top: 8, right: 9, child: Icon(CupertinoIcons.info_circle, size: 15, color: c.text3)),
          ],
        ),
      ),
    );
  }
}

String _accuracy(Stats? s) => s?.accuracy == null || s!.messagesTotal == 0 ? '—' : '${(s.accuracy! * 100).round()}%';

/// What each number on the stats card means, with the learner's own values.
class _ProgressSheet extends StatelessWidget {
  const _ProgressSheet({required this.stats});
  final Stats? stats;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final l = context.s;
    final s = stats;
    final accuracy = _accuracy(s);
    Widget row(String value, String label, String about, {IconData? icon}) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: CardBox(
        padding: const EdgeInsets.fromLTRB(14, 14, 16, 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 92,
              child: Column(
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (icon != null) ...[Icon(icon, size: 16, color: c.accent), const SizedBox(width: 3)],
                        Text(value, style: T.title2.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
                      ],
                    ),
                  ),
                  Text(
                    label,
                    style: T.footnote.copyWith(color: c.text2, fontSize: 12),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(about, style: T.subhead.copyWith(color: c.text2)),
            ),
          ],
        ),
      ),
    );
    return SheetFrame(
      title: l.yourProgress,
      children: [
        row(
          s == null ? '—' : '${s.streakDays}',
          l.dayStreak(s?.streakDays ?? 5),
          l.streakAbout,
          icon: CupertinoIcons.flame_fill,
        ),
        row(s == null ? '—' : '${s.wordsToday}', l.wordsToday(s?.wordsToday ?? 5), l.wordsTodayAbout),
        row(accuracy, l.accuracy, accuracy == '—' ? '${l.accuracyAbout} ${l.accuracyEmpty}' : l.accuracyAbout),
      ],
    );
  }
}

class _ConversationCard extends StatelessWidget {
  const _ConversationCard({required this.conversation, required this.onTap, this.compact = false});
  final Conversation conversation;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = context.s;
    final topic = topicById(conversation.topicId);
    final title = topicLine(s, conversation.topicId);
    return GestureDetector(
      onTap: onTap,
      child: CardBox(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(color: c.accentTint, borderRadius: BorderRadius.circular(10)),
              child: Icon(topic.icon, size: 18, color: c.accent),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(title, style: T.headline, maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                      const SizedBox(width: 8),
                      // Secondary: grows less with Dynamic Type, so the topic keeps more than 4 letters.
                      Text(
                        timeAgo(s, conversation.updatedAt),
                        style: T.footnote.copyWith(color: c.text3),
                        textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.15),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    conversation.lastMessagePreview.isEmpty ? s.sayHi : conversation.lastMessagePreview,
                    style: T.subhead.copyWith(color: c.text2),
                    maxLines: compact ? 1 : 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            if (!compact) ...[
              const SizedBox(width: 6),
              Padding(
                padding: const EdgeInsets.only(top: 9),
                child: Icon(CupertinoIcons.chevron_forward, size: 16, color: c.text3),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _FreeTalkButton extends StatelessWidget {
  const _FreeTalkButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    return Semantics(
      button: true,
      label: '${s.freeTalk}. ${s.freeTalkSubtitle}',
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(
            gradient: ChattyColors.gradient,
            borderRadius: BorderRadius.circular(R.card),
            boxShadow: context.c.glow,
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.2), shape: BoxShape.circle),
                child: const Icon(CupertinoIcons.mic_fill, size: 18, color: Colors.white),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.freeTalk, style: T.headline.copyWith(color: Colors.white)),
                    Text(s.freeTalkSubtitle, style: T.footnote.copyWith(color: Colors.white.withValues(alpha: 0.85))),
                  ],
                ),
              ),
              const Icon(CupertinoIcons.chevron_forward, size: 16, color: Colors.white),
            ],
          ),
        ),
      ),
    );
  }
}

class _TopicTile extends StatelessWidget {
  const _TopicTile({required this.topic, required this.onTap, this.highlighted = false});
  final Topic topic;
  final VoidCallback onTap;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = context.s;
    final title = s.topicTitle(topic.id);
    final style = T.headline.copyWith(fontSize: 16);
    return Semantics(
      button: true,
      label: '$title. ${s.topicSubtitle(topic.id)}',
      child: GestureDetector(
        onTap: onTap,
        child: CardBox(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(color: c.accentTint, borderRadius: BorderRadius.circular(8)),
                    child: Icon(topic.icon, size: 15, color: c.accent),
                  ),
                  const SizedBox(width: 8),
                  // Several words wrap onto two lines; a single long word («Повседневность» on an
                  // iPhone SE) shrinks a little instead of breaking in the middle.
                  Expanded(
                    child: title.contains(' ')
                        ? Text(title, style: style, maxLines: 2, overflow: TextOverflow.ellipsis)
                        : FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(title, style: style, maxLines: 1),
                          ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: Text(
                  s.topicSubtitle(topic.id),
                  style: T.footnote.copyWith(color: c.text2),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InlineError extends StatelessWidget {
  const _InlineError({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return CardBox(
      padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
      child: Row(
        children: [
          Icon(CupertinoIcons.wifi_exclamationmark, size: 18, color: c.text2),
          const SizedBox(width: 10),
          Expanded(
            child: Text(message, style: T.subhead.copyWith(color: c.text2)),
          ),
          TextButton(
            onPressed: onRetry,
            child: Text(
              context.s.retry,
              style: T.subhead.copyWith(color: c.accent, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
