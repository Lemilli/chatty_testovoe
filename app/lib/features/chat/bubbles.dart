import 'package:flutter/cupertino.dart';
import 'package:flutter/gestures.dart';

import '../../core/l10n.dart';
import '../../core/models.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

final _wordPattern = RegExp(r"[A-Za-z]+(?:['’-][A-Za-z]+)*");

/// Tutor text where every English word can be tapped (opens the word card).
class TappableText extends StatefulWidget {
  const TappableText({super.key, required this.text, required this.onWordTap, this.highlighted, this.style});
  final String text;
  final void Function(String word) onWordTap;
  final String? highlighted;
  final TextStyle? style;

  @override
  State<TappableText> createState() => _TappableTextState();
}

class _TappableTextState extends State<TappableText> {
  final _recognizers = <TapGestureRecognizer>[];

  @override
  void dispose() {
    for (final r in _recognizers) {
      r.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
    final spans = <InlineSpan>[];
    var last = 0;
    for (final m in _wordPattern.allMatches(widget.text)) {
      if (m.start > last) spans.add(TextSpan(text: widget.text.substring(last, m.start)));
      final word = m.group(0)!;
      final rec = TapGestureRecognizer()..onTap = () => widget.onWordTap(word);
      _recognizers.add(rec);
      final isHighlighted = widget.highlighted != null && word.toLowerCase() == widget.highlighted!.toLowerCase();
      spans.add(
        TextSpan(
          text: word,
          recognizer: rec,
          style: isHighlighted ? TextStyle(backgroundColor: c.accentTint, color: c.accent) : null,
        ),
      );
      last = m.end;
    }
    if (last < widget.text.length) spans.add(TextSpan(text: widget.text.substring(last)));
    return Text.rich(
      TextSpan(children: spans),
      style: widget.style ?? T.body.copyWith(color: c.text),
    );
  }
}

const tutorRadius = BorderRadius.only(
  topLeft: Radius.circular(R.tail),
  topRight: Radius.circular(R.bubble),
  bottomLeft: Radius.circular(R.bubble),
  bottomRight: Radius.circular(R.bubble),
);

const userRadius = BorderRadius.only(
  topLeft: Radius.circular(R.bubble),
  topRight: Radius.circular(R.bubble),
  bottomLeft: Radius.circular(R.bubble),
  bottomRight: Radius.circular(R.tail),
);

class TutorBubble extends StatelessWidget {
  const TutorBubble({
    super.key,
    required this.message,
    required this.showTranslation,
    required this.onToggleTranslation,
    required this.isPlaying,
    required this.playProgress,
    required this.onPlay,
    required this.onWordTap,
    this.highlightedWord,
  });

  final Message message;
  final bool showTranslation;
  final VoidCallback onToggleTranslation;
  final bool isPlaying;
  final double playProgress;
  final VoidCallback onPlay;
  final void Function(String word) onWordTap;
  final String? highlightedWord;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.only(right: 36),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(padding: EdgeInsets.only(top: 2), child: ChattyAvatar(size: 28)),
          const SizedBox(width: 8),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
                  decoration: BoxDecoration(color: c.fill, borderRadius: tutorRadius),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TappableText(text: message.text, onWordTap: onWordTap, highlighted: highlightedWord),
                      AnimatedSize(
                        duration: const Duration(milliseconds: 200),
                        curve: Curves.easeOut,
                        alignment: Alignment.topLeft,
                        child: showTranslation && message.translation != null
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(height: 1, color: c.sep, margin: const EdgeInsets.only(top: 10, bottom: 9)),
                                  Text(
                                    message.translation!,
                                    style: T.body.copyWith(fontSize: 16, height: 23 / 16, color: c.text2),
                                  ),
                                ],
                              )
                            : const SizedBox(width: double.infinity),
                      ),
                    ],
                  ),
                ),
                Wrap(
                  spacing: 6,
                  children: [
                    Pill(
                      label: isPlaying ? context.s.stop : context.s.play,
                      icon: isPlaying ? CupertinoIcons.stop_fill : CupertinoIcons.play_fill,
                      tone: isPlaying ? PillTone.accent : PillTone.neutral,
                      progress: isPlaying ? playProgress : null,
                      semanticLabel: isPlaying ? context.s.stopReading : context.s.readAloud,
                      onTap: onPlay,
                    ),
                    if (message.translation != null)
                      Pill(
                        label: showTranslation ? context.s.hideTranslation : context.s.translate,
                        icon: CupertinoIcons.globe,
                        tone: showTranslation ? PillTone.accent : PillTone.neutral,
                        onTap: onToggleTranslation,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class UserBubble extends StatelessWidget {
  const UserBubble({
    super.key,
    required this.message,
    required this.onExplain,
    required this.onRetry,
    required this.onDiscard,
  });
  final Message message;
  final VoidCallback onExplain;
  final VoidCallback onRetry;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final corr = message.correction;
    final failed = message.status == SendStatus.failed;

    Widget content;
    if (corr != null && corr.type == CorrectionType.fixed && corr.segments.isNotEmpty) {
      content = DiffText(corr.segments);
    } else if (corr != null && corr.type == CorrectionType.translated) {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(message.text, style: T.body.copyWith(color: c.text2)),
          Container(height: 1, color: c.accentLine, margin: const EdgeInsets.symmetric(vertical: 8)),
          Text(context.s.inEnglishLabel, style: T.caption.copyWith(color: c.ins, letterSpacing: 0.3)),
          const SizedBox(height: 2),
          Text(
            corr.correctedText,
            style: T.body.copyWith(color: c.ins, fontWeight: FontWeight.w600, height: 25 / 17),
          ),
        ],
      );
    } else {
      content = Text(
        message.text,
        style: T.body.copyWith(color: c.text, height: 27 / 17),
      );
    }

    final fixes = corr?.edits.length ?? 0;
    return Padding(
      padding: const EdgeInsets.only(left: 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (failed) ...[
                Icon(CupertinoIcons.exclamationmark_circle, color: c.danger, size: 22),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 200),
                  opacity: failed ? 0.8 : 1,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
                    decoration: BoxDecoration(color: c.accentTint, borderRadius: userRadius),
                    child: content,
                  ),
                ),
              ),
            ],
          ),
          if (failed)
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    context.s.notSent,
                    style: T.footnote.copyWith(color: c.danger, fontWeight: FontWeight.w600, fontSize: 14),
                  ),
                  Text('  ·  ', style: T.footnote.copyWith(color: c.text3)),
                  _TextAction(
                    label: context.s.retry,
                    icon: CupertinoIcons.arrow_clockwise,
                    color: c.accent,
                    onTap: onRetry,
                  ),
                  Text('  ·  ', style: T.footnote.copyWith(color: c.text3)),
                  _TextAction(label: context.s.delete, color: c.text2, onTap: onDiscard),
                ],
              ),
            )
          else if (message.status == SendStatus.sent)
            Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10,
              children: [
                if (message.isVoice)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(CupertinoIcons.mic, size: 13, color: c.text3),
                      const SizedBox(width: 3),
                      Text(context.s.voiceLabel, style: T.footnote.copyWith(color: c.text3)),
                    ],
                  ),
                if (corr == null)
                  const SizedBox(height: 44)
                else if (corr.isPerfect)
                  Pill(label: context.s.perfect, icon: CupertinoIcons.checkmark_alt, tone: PillTone.success)
                else
                  Pill(
                    label: corr.type == CorrectionType.translated ? context.s.inEnglish : context.s.explain,
                    icon: CupertinoIcons.book,
                    tone: PillTone.neutral,
                    trailing: corr.type == CorrectionType.fixed && fixes > 0 ? context.s.fixes(fixes) : null,
                    onTap: onExplain,
                  ),
              ],
            )
          else
            const SizedBox(height: 14),
        ],
      ),
    );
  }
}

class _TextAction extends StatelessWidget {
  const _TextAction({required this.label, required this.color, required this.onTap, this.icon});
  final String label;
  final Color color;
  final IconData? icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 14, color: color), const SizedBox(width: 3)],
          Text(
            label,
            style: T.footnote.copyWith(color: color, fontWeight: FontWeight.w600, fontSize: 14),
          ),
        ],
      ),
    ),
  );
}

/// "Chatty is thinking…" — avatar + three bouncing dots.
class ThinkingBubble extends StatefulWidget {
  const ThinkingBubble({super.key, this.color});

  /// Bubble color; the chat's tutor fill by default.
  final Color? color;

  @override
  State<ThinkingBubble> createState() => _ThinkingBubbleState();
}

class _ThinkingBubbleState extends State<ThinkingBubble> with SingleTickerProviderStateMixin {
  late final _ctl = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat();

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      liveRegion: true,
      label: context.s.chattyIsThinking,
      child: Row(
        children: [
          const ChattyAvatar(size: 28, state: AvatarState.thinking),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(color: widget.color ?? c.fill, borderRadius: tutorRadius),
            child: AnimatedBuilder(
              animation: _ctl,
              builder: (context, _) => Row(
                children: [
                  for (var i = 0; i < 3; i++) ...[
                    if (i > 0) const SizedBox(width: 5),
                    Builder(
                      builder: (context) {
                        final t = ((_ctl.value - i * 0.15) % 1.0);
                        final up = t < 0.4 ? Curves.easeInOut.transform(1 - (t - 0.2).abs() / 0.2) : 0.0;
                        return Transform.translate(
                          offset: Offset(0, -3 * up.clamp(0.0, 1.0)),
                          child: Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: c.text3.withValues(alpha: 0.35 + 0.65 * up.clamp(0.0, 1.0)),
                              shape: BoxShape.circle,
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),
          Text(context.s.chattyIsThinking, style: T.footnote.copyWith(color: c.text3)),
        ],
      ),
    );
  }
}

class QuickReplies extends StatelessWidget {
  const QuickReplies({super.key, required this.replies, required this.onTap});
  final List<String> replies;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.only(left: 60),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(context.s.tapToAnswer, style: T.footnote.copyWith(color: c.text3)),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final r in replies)
                GestureDetector(
                  onTap: () => onTap(r),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                    decoration: BoxDecoration(
                      color: c.surface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: c.accentLine, width: 1.5),
                    ),
                    child: Text(r, style: T.callout.copyWith(color: c.accent)),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class DateSeparator extends StatelessWidget {
  const DateSeparator({super.key, required this.label, required this.time});
  final String label, time;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Center(
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: label,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            TextSpan(text: ' $time'),
          ],
        ),
        style: T.footnote.copyWith(color: c.text3),
      ),
    );
  }
}

/// "First conversation — done!": Chatty in a party hat and what the stretch added up to.
class MilestoneCard extends StatelessWidget {
  const MilestoneCard({super.key, required this.title, required this.stats});
  final String title, stats;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      container: true,
      label: '$title. $stats',
      excludeSemantics: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
        decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(R.bubble), boxShadow: c.e1),
        child: Column(
          children: [
            const Sticker('celebrating', size: 112),
            Text(title, style: T.headline, textAlign: TextAlign.center),
            const SizedBox(height: 4),
            Text(
              stats,
              style: T.subhead.copyWith(color: c.text2),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
