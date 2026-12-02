import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api.dart';
import '../../core/l10n.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/speech.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

/// "Explanation": the corrected sentence + one card per change with the rule in the learner's language.
class ExplainSheet extends StatelessWidget {
  const ExplainSheet({super.key, required this.message, required this.nativeLanguage, required this.onUse});
  final Message message;
  final String nativeLanguage;
  final ValueChanged<String> onUse;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final corr = message.correction!;
    final translated = corr.type == CorrectionType.translated;
    final s = context.s;
    final lang = s.languageName(nativeLanguage);

    return SheetFrame(
      title: translated ? s.sayItInEnglish : s.explanation,
      footer: translated
          ? Row(
              children: [
                Expanded(
                  child: _SecondaryButton(
                    label: s.useThis,
                    icon: CupertinoIcons.pencil,
                    onTap: () {
                      Navigator.of(context).pop();
                      onUse(corr.correctedText);
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: GradientButton(label: s.gotIt, onPressed: () => Navigator.of(context).pop()),
                ),
              ],
            )
          : GradientButton(label: s.gotIt, onPressed: () => Navigator.of(context).pop()),
      children: [
        if (translated) ...[
          SectionLabel(s.youWrote),
          CardBox(
            child: Text(message.text, style: T.body.copyWith(color: c.text2)),
          ),
          const SizedBox(height: 20),
          SectionLabel(s.inEnglish),
          CardBox(
            child: Text(
              corr.correctedText,
              style: T.body.copyWith(fontWeight: FontWeight.w600, color: c.ins, height: 27 / 17),
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(s.tryInEnglish, style: T.subhead.copyWith(color: c.text2)),
          ),
        ] else ...[
          SectionLabel(s.yourMessageCorrected),
          CardBox(child: DiffText(corr.segments)),
          const SizedBox(height: 22),
          SectionLabel(
            s.whatChanged(corr.edits.length),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(CupertinoIcons.globe, size: 13, color: c.text3),
                const SizedBox(width: 4),
                Text(s.rulesIn(lang), style: T.footnote.copyWith(color: c.text3)),
              ],
            ),
          ),
          for (final e in corr.edits) ...[
            CardBox(
              padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: _EditLine(edit: e)),
                      if (e.category.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                          decoration: BoxDecoration(color: c.fill, borderRadius: BorderRadius.circular(R.tag)),
                          child: Text(e.category, style: T.caption.copyWith(color: c.text2, fontSize: 11)),
                        ),
                      ],
                    ],
                  ),
                  if (e.rule.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(e.rule, style: T.subhead.copyWith(color: c.text2)),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
        ],
      ],
    );
  }
}

class _EditLine extends StatelessWidget {
  const _EditLine({required this.edit});
  final Edit edit;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final del = TextStyle(
      color: c.del,
      backgroundColor: c.delBg,
      decoration: TextDecoration.lineThrough,
      decorationColor: c.del,
    );
    final ins = TextStyle(color: c.ins, backgroundColor: c.insBg, fontWeight: FontWeight.w600);
    return Text.rich(
      TextSpan(
        children: [
          if (edit.from.isNotEmpty) TextSpan(text: edit.from, style: del),
          if (edit.from.isNotEmpty && edit.to.isNotEmpty)
            TextSpan(
              text: '  →  ',
              style: TextStyle(color: c.text3),
            ),
          if (edit.from.isEmpty)
            TextSpan(
              text: '+ ',
              style: TextStyle(color: c.ins),
            ),
          if (edit.to.isNotEmpty) TextSpan(text: edit.to, style: ins),
          if (edit.to.isEmpty)
            TextSpan(
              text: '  ${context.s.removed}',
              style: TextStyle(color: c.text3),
            ),
        ],
      ),
      style: T.body.copyWith(height: 24 / 17),
    );
  }
}

class _SecondaryButton extends StatelessWidget {
  const _SecondaryButton({required this.label, required this.onTap, this.icon});
  final String label;
  final IconData? icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 56,
        decoration: BoxDecoration(color: c.accentTint, borderRadius: BorderRadius.circular(R.card)),
        alignment: Alignment.center,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[Icon(icon, size: 17, color: c.accent), const SizedBox(width: 6)],
            Text(label, style: T.headline.copyWith(color: c.accent)),
          ],
        ),
      ),
    );
  }
}

/// "What to say?": ideas, tappable phrases, and an example answer.
class HintSheet extends ConsumerWidget {
  const HintSheet({super.key, required this.hint, required this.onInsert});
  final Hint hint;

  /// [replace] = put the text into the composer instead of appending.
  final void Function(String text, {bool replace}) onInsert;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final tts = ref.watch(ttsProvider);
    final rate = ref.watch(profileProvider).value?.settings.speechRate ?? SpeechRate.normal;
    const exampleId = 'hint-example';

    return SheetFrame(
      title: context.s.whatToSay,
      titleIcon: CupertinoIcons.lightbulb,
      children: [
        if (hint.question.isNotEmpty) ...[
          Text.rich(
            TextSpan(
              children: [
                TextSpan(text: context.s.chattyAsked),
                TextSpan(
                  text: '“${hint.question}”',
                  style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
                ),
              ],
            ),
            style: T.subhead.copyWith(color: c.text2),
          ),
          const SizedBox(height: 18),
        ],
        if (hint.ideas.isNotEmpty) ...[
          SectionLabel(context.s.ideas),
          CardBox(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final idea in hint.ideas)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          margin: const EdgeInsets.only(top: 8, right: 10),
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(color: c.hintIcon, shape: BoxShape.circle),
                        ),
                        Expanded(
                          child: Text(idea, style: T.body.copyWith(height: 22 / 17)),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 18),
        ],
        if (hint.phrases.isNotEmpty) ...[
          SectionLabel(
            context.s.usefulPhrases,
            trailing: Text(context.s.tapToAdd, style: T.footnote.copyWith(color: c.text3)),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final p in hint.phrases)
                GestureDetector(
                  onTap: () {
                    Navigator.of(context).pop();
                    onInsert(_openEnded(p));
                  },
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(12, 9, 14, 9),
                    decoration: BoxDecoration(
                      color: c.surface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: c.sep),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(CupertinoIcons.add, size: 14, color: c.accent),
                        const SizedBox(width: 6),
                        Flexible(child: Text(p, style: T.callout)),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 18),
        ],
        if (hint.example.isNotEmpty) ...[
          SectionLabel(context.s.exampleAnswer),
          CardBox(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(2, 2, 2, 12),
                  child: Text(hint.example, style: T.body),
                ),
                Row(
                  children: [
                    GestureDetector(
                      onTap: () => ref.read(ttsProvider).toggle(exampleId, hint.example, rate),
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(color: c.fill, borderRadius: BorderRadius.circular(R.input)),
                        child: Icon(
                          tts.isPlaying(exampleId) ? CupertinoIcons.stop_fill : CupertinoIcons.play_fill,
                          size: 16,
                          color: c.accent,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: GestureDetector(
                        onTap: () {
                          Navigator.of(context).pop();
                          onInsert(hint.example, replace: true);
                        },
                        child: Container(
                          height: 44,
                          decoration: BoxDecoration(color: c.accentTint, borderRadius: BorderRadius.circular(R.input)),
                          alignment: Alignment.center,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(CupertinoIcons.pencil, size: 16, color: c.accent),
                              const SizedBox(width: 6),
                              Text(context.s.useThis, style: T.headline.copyWith(color: c.accent, fontSize: 16)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  /// "My favorite was…" → "My favorite was " so the learner keeps typing.
  static String _openEnded(String phrase) {
    final p = phrase.trim();
    if (p.endsWith('…') || p.endsWith('...')) return '${p.replaceAll(RegExp(r'(…|\.\.\.)$'), '').trimRight()} ';
    return '$p ';
  }
}

/// Word card: translation into the native language, a learner-friendly definition, save to Words.
class WordSheet extends ConsumerStatefulWidget {
  const WordSheet({super.key, required this.word, required this.context});
  final String word;
  final String context;

  @override
  ConsumerState<WordSheet> createState() => _WordSheetState();
}

class _WordSheetState extends ConsumerState<WordSheet> {
  WordCard? _card;
  ApiException? _error;
  bool _saving = false;
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final card = await ref.read(apiProvider).lookupWord(widget.word, widget.context);
      if (mounted) setState(() => _card = card);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final saved = await ref.read(apiProvider).saveWord(_card!, widget.context);
      ref.read(wordsProvider.notifier).added(saved);
      if (mounted) setState(() => _saved = true);
    } on ApiException catch (e) {
      if (mounted) showToast(context, context.s.error(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final card = _card;
    final tts = ref.watch(ttsProvider);
    final rate = ref.watch(profileProvider).value?.settings.speechRate ?? SpeechRate.normal;
    const id = 'word-sheet';

    return SheetFrame(
      title: '',
      footer: card == null
          ? null
          : GradientButton(
              label: _saved ? context.s.savedToWords : context.s.saveWord,
              icon: _saved ? CupertinoIcons.checkmark_alt : CupertinoIcons.bookmark,
              loading: _saving,
              onPressed: _saved ? null : _save,
            ),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Flexible(child: Text(card?.word ?? widget.word.toLowerCase(), style: T.largeTitle)),
            const SizedBox(width: 10),
            GestureDetector(
              onTap: () => ref.read(ttsProvider).toggle(id, card?.word ?? widget.word, rate),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: c.sep),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (card != null && card.ipa.isNotEmpty) ...[
                      Text(card.ipa, style: T.subhead.copyWith(color: c.text2)),
                      const SizedBox(width: 6),
                    ],
                    Icon(
                      tts.isPlaying(id) ? CupertinoIcons.speaker_3_fill : CupertinoIcons.speaker_2_fill,
                      size: 16,
                      color: c.accent,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        if (card != null && card.partOfSpeech.isNotEmpty)
          Text(
            card.partOfSpeech,
            style: T.subhead.copyWith(color: c.text2, fontStyle: FontStyle.italic),
          ),
        const SizedBox(height: 14),
        if (_error != null)
          CardBox(
            child: Column(
              children: [
                Text(context.s.couldntLookUp, style: T.headline),
                const SizedBox(height: 4),
                Text(
                  context.s.error(_error!),
                  style: T.subhead.copyWith(color: c.text2),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: _load,
                  child: Text(context.s.tryAgain, style: T.headline.copyWith(color: c.accent)),
                ),
              ],
            ),
          )
        else if (card == null)
          const CardBox(
            child: SizedBox(height: 90, child: Center(child: CupertinoActivityIndicator())),
          )
        else
          CardBox(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (card.translation.isNotEmpty) Text(card.translation, style: T.title3),
                if (card.definition.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(card.definition, style: T.body.copyWith(height: 23 / 17)),
                ],
                if (card.example.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    '“${card.example}”',
                    style: T.subhead.copyWith(color: c.text2, fontStyle: FontStyle.italic),
                  ),
                ],
                if (card.note != null) ...[
                  const SizedBox(height: 8),
                  Text(card.note!, style: T.subhead.copyWith(color: c.text2)),
                ],
              ],
            ),
          ),
        const SizedBox(height: 12),
        CardBox(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const ChattyAvatar(size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(context.s.fromYourChat, style: T.footnote.copyWith(color: c.text3)),
                    const SizedBox(height: 2),
                    _HighlightedSentence(sentence: widget.context, word: widget.word),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _HighlightedSentence extends StatelessWidget {
  const _HighlightedSentence({required this.sentence, required this.word});
  final String sentence, word;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final i = sentence.toLowerCase().indexOf(word.toLowerCase());
    if (i < 0) return Text(sentence, style: T.body);
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: sentence.substring(0, i)),
          TextSpan(
            text: sentence.substring(i, i + word.length),
            style: TextStyle(color: c.accent, backgroundColor: c.accentTint, fontWeight: FontWeight.w600),
          ),
          TextSpan(text: sentence.substring(i + word.length)),
        ],
      ),
      style: T.body,
    );
  }
}
