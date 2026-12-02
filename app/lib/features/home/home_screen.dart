import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/catalog.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'shell.dart';

String timeAgo(DateTime t) {
  final now = DateTime.now();
  final diff = now.difference(t);
  if (diff.inMinutes < 1) return 'Just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(t.year, t.month, t.day);
  if (day == today) return DateFormat('h:mm a').format(t);
  if (today.difference(day).inDays == 1) return 'Yesterday';
  if (today.difference(day).inDays < 7) return DateFormat('EEE').format(t);
  return DateFormat('MMM d').format(t);
}

String greeting(DateTime now) {
  final h = now.hour;
  if (h >= 5 && h < 12) return 'Good morning';
  if (h >= 12 && h < 18) return 'Good afternoon';
  return 'Good evening';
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

    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
      slivers: [
        CupertinoSliverRefreshControl(onRefresh: () async {
          ref.invalidate(statsProvider);
          ref.invalidate(conversationsProvider);
          await ref.read(conversationsProvider.future).catchError((_) => <Conversation>[]);
        }),
        SliverSafeArea(
          bottom: false,
          sliver: SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            sliver: SliverList.list(children: [
              Text(DateFormat('EEEE, MMMM d').format(now).toUpperCase(),
                  style: T.footnote.copyWith(color: c.text3, fontWeight: FontWeight.w600, letterSpacing: 0.3)),
              const SizedBox(height: 2),
              Text('${greeting(now)}, ${user.name}',
                  style: T.largeTitle.copyWith(fontSize: 32, height: 38 / 32, letterSpacing: -0.6)),
              const SizedBox(height: 16),
              _StatsCard(stats: stats.value),
              if (conversations.hasError && list.isEmpty) ...[
                const SizedBox(height: 16),
                _InlineError(
                  message: 'Couldn’t load your conversations.',
                  onRetry: () => ref.invalidate(conversationsProvider),
                ),
              ],
              if (list.isNotEmpty) ...[
                const SizedBox(height: 24),
                Text('Continue', style: T.title3),
                const SizedBox(height: 10),
                _ConversationCard(conversation: list.first, onTap: () => openChat(context, ref, conversationId: list.first.id)),
              ],
              const SizedBox(height: 12),
              _FreeTalkButton(onTap: () => openChat(context, ref, topicId: null)),
              const SizedBox(height: 28),
              Row(
                children: [
                  Expanded(child: Text('Topics', style: T.title3)),
                  Icon(CupertinoIcons.sparkles, size: 13, color: c.text3),
                  const SizedBox(width: 4),
                  Text('Chatty starts the chat', style: T.footnote.copyWith(color: c.text3)),
                ],
              ),
              const SizedBox(height: 10),
            ]),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverGrid.builder(
            itemCount: topics.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              mainAxisExtent: 108,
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
            sliver: SliverList.list(children: [
              Text('Recent conversations', style: T.title3),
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
                      child: const Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(CupertinoIcons.trash, color: Colors.white, size: 20),
                          SizedBox(height: 2),
                          Text('Delete', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                    onDismissed: (_) async {
                      try {
                        await ref.read(apiProvider).deleteConversation(conv.id);
                      } catch (e) {
                        if (context.mounted) showToast(context, '$e');
                      }
                      ref.invalidate(conversationsProvider);
                      ref.invalidate(statsProvider);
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
                child: Text('Swipe left on a conversation to delete it.',
                    textAlign: TextAlign.center, style: T.footnote.copyWith(color: c.text3)),
              ),
            ]),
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
    final s = stats;
    Widget cell(String value, String label, {IconData? icon}) => Expanded(
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (icon != null) ...[Icon(icon, size: 16, color: c.accent), const SizedBox(width: 3)],
                  Text(value, style: T.title2.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
                ],
              ),
              Text(label, style: T.footnote.copyWith(color: c.text2, fontSize: 12)),
            ],
          ),
        );
    Widget divider() => Container(width: 0.5, height: 32, color: c.sep);
    return CardBox(
      padding: const EdgeInsets.fromLTRB(8, 10, 8, 10),
      child: Row(
        children: [
          const Sticker('love', size: 64, semanticLabel: 'Chatty holding a heart'),
          cell(s == null ? '—' : '${s.streakDays}', 'day streak', icon: CupertinoIcons.flame_fill),
          divider(),
          cell(s == null ? '—' : '${s.wordsToday}', 'words today'),
          divider(),
          cell(s?.accuracy == null || s!.messagesTotal == 0 ? '—' : '${(s.accuracy! * 100).round()}%', 'accuracy'),
        ],
      ),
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
    final topic = topicById(conversation.topicId);
    final title = conversation.topicId == null
        ? 'Free talk'
        : '${topic.title} · ${topic.subtitle[0].toLowerCase()}${topic.subtitle.substring(1)}';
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
                      Expanded(child: Text(title, style: T.headline, maxLines: 1, overflow: TextOverflow.ellipsis)),
                      const SizedBox(width: 8),
                      Text(timeAgo(conversation.updatedAt), style: T.footnote.copyWith(color: c.text3)),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    conversation.lastMessagePreview.isEmpty ? 'Say hi to Chatty' : conversation.lastMessagePreview,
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
    return Semantics(
      button: true,
      label: 'Free talk. Chat with Chatty about anything',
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
                    Text('Free talk', style: T.headline.copyWith(color: Colors.white)),
                    Text('Chat with Chatty about anything',
                        style: T.footnote.copyWith(color: Colors.white.withValues(alpha: 0.85))),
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
    return Semantics(
      button: true,
      label: '${topic.title}. ${topic.subtitle}',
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
                  Expanded(child: Text(topic.title, style: T.headline.copyWith(fontSize: 16), maxLines: 2, overflow: TextOverflow.ellipsis)),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: Text(topic.subtitle,
                    style: T.footnote.copyWith(color: c.text2), maxLines: 2, overflow: TextOverflow.ellipsis),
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
          Expanded(child: Text(message, style: T.subhead.copyWith(color: c.text2))),
          TextButton(onPressed: onRetry, child: Text('Retry', style: T.subhead.copyWith(color: c.accent, fontWeight: FontWeight.w600))),
        ],
      ),
    );
  }
}
