import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/speech.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../chat/sheets.dart';

class WordsScreen extends ConsumerStatefulWidget {
  const WordsScreen({super.key});

  @override
  ConsumerState<WordsScreen> createState() => _WordsScreenState();
}

class _WordsScreenState extends ConsumerState<WordsScreen> {
  String _query = '';

  /// Controlled, so the field always shows the query that filters the list.
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = context.s;
    final words = ref.watch(wordsProvider);
    final all = words.value ?? const <SavedWord>[];
    // The search field disappears with the last word: forget the query too, or a later
    // word would be filtered out by a search the learner can no longer see.
    if (all.isEmpty && words.hasValue && _query.isNotEmpty) {
      _query = '';
      _search.clear();
    }
    final q = _query.trim().toLowerCase();
    final filtered = q.isEmpty
        ? all
        : all
              .where((w) => w.card.word.toLowerCase().contains(q) || w.card.translation.toLowerCase().contains(q))
              .toList();

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    String bucket(SavedWord w) {
      final d = DateTime(w.createdAt.year, w.createdAt.month, w.createdAt.day);
      if (d == today) return s.today;
      if (calendarDaysBetween(d, today) == 1) return s.yesterday;
      return s.earlier;
    }

    final groups = <String, List<SavedWord>>{};
    for (final w in filtered) {
      groups.putIfAbsent(bucket(w), () => []).add(w);
    }

    return SafeArea(
      bottom: false,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        slivers: [
          CupertinoSliverRefreshControl(
            onRefresh: () async {
              ref.invalidate(wordsProvider);
              await ref.read(wordsProvider.future).catchError((_) => <SavedWord>[]);
            },
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            sliver: SliverList.list(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Expanded(child: Text(s.words, style: T.largeTitle)),
                    if (all.isNotEmpty) Text(s.savedCount(all.length), style: T.subhead.copyWith(color: c.text3)),
                  ],
                ),
                if (all.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  CupertinoSearchTextField(
                    controller: _search,
                    placeholder: s.searchWords,
                    onChanged: (v) => setState(() => _query = v),
                    style: T.body.copyWith(color: c.text),
                    backgroundColor: c.fill,
                  ),
                ],
                const SizedBox(height: 16),
              ],
            ),
          ),
          if (words.isLoading && words.value == null)
            const SliverFillRemaining(hasScrollBody: false, child: Center(child: CupertinoActivityIndicator()))
          else if (words.hasError && all.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: ErrorView(
                title: s.couldntLoadWords,
                message: s.error(words.error!),
                onRetry: () => ref.invalidate(wordsProvider),
              ),
            )
          else if (all.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 80),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Sticker('cute', size: 170, semanticLabel: 'Chatty resting her chin on her hands'),
                    const SizedBox(height: 8),
                    Text(s.noSavedWords, style: T.title2, textAlign: TextAlign.center),
                    const SizedBox(height: 6),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 32),
                      child: Text(
                        s.tapWordToSave,
                        style: T.body.copyWith(color: c.text2),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else if (filtered.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(top: 40),
                child: Text(
                  s.nothingFound(_query),
                  textAlign: TextAlign.center,
                  style: T.body.copyWith(color: c.text2),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverList.list(
                children: [
                  for (final entry in groups.entries) ...[
                    SectionLabel(entry.key),
                    Container(
                      decoration: BoxDecoration(
                        color: c.surface,
                        borderRadius: BorderRadius.circular(R.card),
                        boxShadow: c.e1,
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
                          for (var i = 0; i < entry.value.length; i++) ...[
                            if (i > 0)
                              Padding(
                                padding: const EdgeInsets.only(left: 16),
                                child: Divider(height: 0.5, thickness: 0.5, color: c.sep),
                              ),
                            _WordRow(word: entry.value[i]),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],
                ],
              ),
            ),
          SliverToBoxAdapter(child: SizedBox(height: 60 + MediaQuery.of(context).padding.bottom)),
        ],
      ),
    );
  }
}

class _WordRow extends ConsumerWidget {
  const _WordRow({required this.word});
  final SavedWord word;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final tts = ref.watch(ttsProvider);
    final rate = ref.watch(profileProvider).value?.settings.speechRate ?? SpeechRate.normal;
    final playing = tts.isPlaying('word-${word.id}');
    return Dismissible(
      key: ValueKey(word.id),
      direction: DismissDirection.endToStart,
      background: Container(
        color: c.danger,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        child: const Icon(CupertinoIcons.trash, color: Colors.white),
      ),
      onDismissed: (_) => ref.read(wordsProvider.notifier).remove(word).catchError((Object e) {
        if (context.mounted) showToast(context, context.s.error(e));
      }),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => showChattySheet(context, maxHeightFactor: 0.85, builder: (_) => WordSheet.saved(word)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 6, 10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: word.card.word,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          if (word.card.translation.isNotEmpty)
                            TextSpan(
                              text: ' · ${word.card.translation}',
                              style: TextStyle(color: c.text2),
                            ),
                        ],
                      ),
                      style: T.body.copyWith(height: 22 / 17),
                    ),
                    if (word.context.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          '“${word.context}”',
                          style: T.footnote.copyWith(color: c.text3),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: context.s.pronounce,
                onPressed: () => ref.read(ttsProvider).toggle('word-${word.id}', word.card.word, rate),
                icon: Icon(
                  playing ? CupertinoIcons.speaker_3_fill : CupertinoIcons.speaker_2,
                  size: 20,
                  color: c.accent,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
