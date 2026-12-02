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
import 'bubbles.dart';

/// "Explanation": the corrected sentence + one card per change with the rule in the learner's language,
/// then "Still unsure?": suggested questions, a free-form question field and the Q&A history.
class ExplainSheet extends StatefulWidget {
  const ExplainSheet({
    super.key,
    required this.message,
    required this.nativeLanguage,
    required this.onUse,
    required this.onAsk,
  });
  final Message message;
  final String nativeLanguage;
  final ValueChanged<String> onUse;

  /// Asks Chatty a follow-up question about this message (throws [ApiException]).
  final Future<FollowUp> Function(String question) onAsk;

  /// The server keeps at most this many questions per message.
  static const maxFollowUps = 10;

  @override
  State<ExplainSheet> createState() => _ExplainSheetState();
}

class _ExplainSheetState extends State<ExplainSheet> {
  final _input = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  late List<FollowUp> _followUps = widget.message.followUps;
  String? _asking;
  String? _error;
  bool _limitReached = false;

  @override
  void initState() {
    super.initState();
    _input.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _input.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  bool get _atLimit => _limitReached || _followUps.length >= ExplainSheet.maxFollowUps;

  Future<void> _ask(String text) async {
    final question = text.trim();
    if (question.isEmpty || _asking != null || _atLimit) return;
    _focus.unfocus(); // give the answer the room the keyboard took
    setState(() {
      _asking = question;
      _error = null;
    });
    _input.clear();
    _scrollToEnd();
    try {
      final answer = await widget.onAsk(question);
      if (!mounted) return;
      setState(() {
        _followUps = [..._followUps, answer];
        _asking = null;
      });
      _scrollToEnd();
    } catch (e) {
      if (!mounted) return;
      final s = context.s;
      setState(() {
        _asking = null;
        if (e is ApiException && e.code == 'follow_up_limit_reached') {
          _limitReached = true;
        } else {
          _error = s.error(e);
          if (_input.text.isEmpty) _input.text = question; // nothing is lost: send again
        }
      });
    }
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final corr = widget.message.correction!;
    final translated = corr.type == CorrectionType.translated;
    final s = context.s;
    final lang = s.languageName(widget.nativeLanguage);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;

    final gotIt = GradientButton(label: s.gotIt, onPressed: () => Navigator.of(context).pop());
    final footer = translated
        ? Row(
            children: [
              Expanded(
                child: _SecondaryButton(
                  label: s.useThis,
                  icon: CupertinoIcons.pencil,
                  onTap: () {
                    Navigator.of(context).pop();
                    widget.onUse(corr.correctedText);
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(child: gotIt),
            ],
          )
        : gotIt;

    final asked = {for (final f in _followUps) f.question, ?_asking};
    final suggestions = corr.followUpSuggestions.where((q) => q.trim().isNotEmpty && !asked.contains(q)).toList();

    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: SheetFrame(
        title: translated ? s.sayItInEnglish : s.explanation,
        controller: _scroll,
        // While typing a question the keyboard needs the room; "Got it" comes back when it closes.
        footer: keyboard > 0 ? null : footer,
        children: [
          if (translated) ...[
            SectionLabel(s.youWrote),
            CardBox(
              child: Text(widget.message.text, style: T.body.copyWith(color: c.text2)),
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
            const SizedBox(height: 10),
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
                            child: Text(
                              context.s.grammarTag(e.category),
                              style: T.caption.copyWith(color: c.text2, fontSize: 11),
                            ),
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

          // --- Still unsure? ---
          const SizedBox(height: 6),
          SectionLabel(s.stillUnsure),
          for (final f in _followUps) ...[
            _QuestionBubble(f.question),
            const SizedBox(height: 8),
            _AnswerBubble(f.answer),
            const SizedBox(height: 14),
          ],
          if (_asking != null) ...[
            _QuestionBubble(_asking!),
            const SizedBox(height: 8),
            ThinkingBubble(color: c.surface),
            const SizedBox(height: 14),
          ],
          if (_atLimit)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: Text(s.followUpLimit, style: T.subhead.copyWith(color: c.text3)),
            )
          else ...[
            if (_asking == null && suggestions.isNotEmpty) ...[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [for (final q in suggestions) _SuggestionChip(q, onTap: () => _ask(q))],
              ),
              const SizedBox(height: 10),
            ],
            _QuestionField(
              controller: _input,
              focusNode: _focus,
              enabled: _asking == null,
              onSend: () => _ask(_input.text),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Text(_error!, style: T.footnote.copyWith(color: c.danger)),
              ),
          ],
        ],
      ),
    );
  }
}

class _QuestionBubble extends StatelessWidget {
  const _QuestionBubble(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Align(
      alignment: Alignment.centerRight,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.78),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(color: c.accentTint, borderRadius: userRadius),
          child: Text(text, style: T.body.copyWith(height: 23 / 17)),
        ),
      ),
    );
  }
}

class _AnswerBubble extends StatelessWidget {
  const _AnswerBubble(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const ChattyAvatar(size: 28),
        const SizedBox(width: 8),
        Flexible(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(color: c.surface, borderRadius: tutorRadius, boxShadow: c.e1),
            child: SelectableText(
              text,
              style: T.body.copyWith(color: c.text, height: 24 / 17),
            ),
          ),
        ),
        const SizedBox(width: 24),
      ],
    );
  }
}

class _SuggestionChip extends StatelessWidget {
  const _SuggestionChip(this.text, {required this.onTap});
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      button: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 36),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: c.sep),
          ),
          child: Text(
            text,
            style: T.subhead.copyWith(fontWeight: FontWeight.w500, color: c.text),
          ),
        ),
      ),
    );
  }
}

class _QuestionField extends StatelessWidget {
  const _QuestionField({
    required this.controller,
    required this.focusNode,
    required this.enabled,
    required this.onSend,
  });
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool enabled;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = context.s;
    final canSend = enabled && controller.text.trim().isNotEmpty;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            alignment: Alignment.centerLeft,
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: c.sep),
            ),
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              enabled: enabled,
              minLines: 1,
              maxLines: 4,
              maxLength: 300,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.send,
              // Reveal the whole pill (and the list's bottom padding) above the keyboard, not just the caret.
              scrollPadding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
              onSubmitted: (_) => onSend(),
              style: T.body.copyWith(color: c.text, height: 22 / 17),
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                counterText: '',
                contentPadding: const EdgeInsets.symmetric(vertical: 11),
                hintText: s.askFollowUp,
                hintStyle: T.body.copyWith(color: c.text3, height: 22 / 17),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Semantics(
          button: true,
          enabled: canSend,
          label: s.send,
          child: GestureDetector(
            onTap: canSend ? onSend : null,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: canSend ? null : c.fill2,
                gradient: canSend ? ChattyColors.gradient : null,
                shape: BoxShape.circle,
              ),
              child: Icon(CupertinoIcons.arrow_up, size: 20, color: canSend ? Colors.white : c.text3),
            ),
          ),
        ),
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
  const _SecondaryButton({required this.label, required this.onTap, this.icon, this.foreground, this.background});
  final String label;
  final IconData? icon;
  final VoidCallback onTap;
  final Color? foreground, background;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final fg = foreground ?? c.accent;
    return Semantics(
      button: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 56,
          decoration: BoxDecoration(
            color: background ?? c.accentTint,
            borderRadius: BorderRadius.circular(R.card),
            boxShadow: background == null ? null : c.e1,
          ),
          alignment: Alignment.center,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[Icon(icon, size: 17, color: fg), const SizedBox(width: 6)],
              Flexible(
                child: Text(label, style: T.headline.copyWith(color: fg)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "What to say?": ideas, tappable phrases, and an example answer.
///
/// The example answer is hidden behind a tap and can't
/// be pasted into the message: the learner should try to answer on their own first.
class HintSheet extends ConsumerStatefulWidget {
  const HintSheet({super.key, required this.hint, required this.onInsert});
  final Hint hint;

  /// [replace] = put the text into the composer instead of appending.
  final void Function(String text, {bool replace}) onInsert;

  @override
  ConsumerState<HintSheet> createState() => _HintSheetState();
}

class _HintSheetState extends ConsumerState<HintSheet> {
  bool _showExample = false;

  Hint get hint => widget.hint;

  @override
  Widget build(BuildContext context) {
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
                    widget.onInsert(_openEnded(p));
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
          if (!_showExample)
            Semantics(
              button: true,
              child: GestureDetector(
                onTap: () => setState(() => _showExample = true),
                child: CardBox(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                  child: Row(
                    children: [
                      Icon(CupertinoIcons.eye, size: 20, color: c.accent),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(context.s.showExample, style: T.headline.copyWith(color: c.accent)),
                            const SizedBox(height: 2),
                            Text(context.s.tryOwnAnswerFirst, style: T.footnote.copyWith(color: c.text3)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )
          else
            CardBox(
              padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(hint.example, style: T.body),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Semantics(
                    button: true,
                    label: context.s.play,
                    child: GestureDetector(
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
/// Opened from a word in the chat (looked up, can be saved) or from Words (already saved, can be removed).
class WordSheet extends ConsumerStatefulWidget {
  const WordSheet({super.key, required this.word, required this.context}) : saved = null;

  /// A word from the Words tab: everything is already known, no lookup.
  WordSheet.saved(SavedWord this.saved, {super.key}) : word = saved.card.word, context = saved.context;

  final String word;
  final String context;
  final SavedWord? saved;

  @override
  ConsumerState<WordSheet> createState() => _WordSheetState();
}

class _WordSheetState extends ConsumerState<WordSheet> {
  WordCard? _card;
  ApiException? _error;
  bool _saving = false;
  bool _saved = false;

  bool _removing = false;

  @override
  void initState() {
    super.initState();
    final saved = widget.saved;
    if (saved != null) {
      _card = saved.card;
      _saved = true;
    } else {
      _load();
    }
  }

  Future<void> _remove() async {
    setState(() => _removing = true);
    try {
      await ref.read(wordsProvider.notifier).remove(widget.saved!);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() => _removing = false);
        showToast(context, context.s.error(e));
      }
    }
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
    // Read before the await: the sheet may be closed while the request is in flight.
    final words = ref.read(wordsProvider.notifier);
    try {
      final saved = await ref.read(apiProvider).saveWord(_card!, widget.context);
      words.added(saved);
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
          : widget.saved != null
          ? _SecondaryButton(
              label: context.s.removeFromWords,
              icon: CupertinoIcons.trash,
              foreground: c.danger,
              background: c.surface,
              onTap: _removing ? () {} : _remove,
            )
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
          Text(context.s.partOfSpeech(card.partOfSpeech), style: T.subhead.copyWith(color: c.text2)),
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
                  Text('“${card.example}”', style: T.subhead.copyWith(color: c.text2)),
                ],
                if (card.note != null) ...[
                  const SizedBox(height: 8),
                  Text(card.note!, style: T.subhead.copyWith(color: c.text2)),
                ],
              ],
            ),
          ),
        if (widget.context.trim().isNotEmpty) ...[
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
