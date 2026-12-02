import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lottie/lottie.dart';

import 'l10n.dart';
import 'models.dart';
import 'theme.dart';

/// Primary CTA with the brand gradient and glow.
class GradientButton extends StatelessWidget {
  const GradientButton({
    super.key,
    required this.label,
    this.onPressed,
    this.loading = false,
    this.icon,
    this.height = 56,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final IconData? icon;
  final double height;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: GestureDetector(
        onTap: enabled
            ? () {
                HapticFeedback.lightImpact();
                onPressed!();
              }
            : null,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 150),
          opacity: onPressed == null ? 0.45 : 1,
          child: Container(
            height: height,
            decoration: BoxDecoration(
              gradient: ChattyColors.gradient,
              borderRadius: BorderRadius.circular(R.card),
              boxShadow: onPressed == null ? null : context.c.glow,
            ),
            alignment: Alignment.center,
            child: loading
                ? const CupertinoActivityIndicator(color: Colors.white)
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (icon != null) ...[Icon(icon, color: Colors.white, size: 19), const SizedBox(width: 8)],
                      Flexible(
                        child: Text(
                          label,
                          style: T.headline.copyWith(color: Colors.white),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

enum PillTone { neutral, accent, hint, success }

/// Small action pill under bubbles (Play, Translate, Explain…). Hit area is 44pt tall.
class Pill extends StatelessWidget {
  const Pill({
    super.key,
    required this.label,
    this.icon,
    this.onTap,
    this.tone = PillTone.neutral,
    this.trailing,
    this.progress,
    this.semanticLabel,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final PillTone tone;
  final String? trailing;
  final double? progress;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final (bg, fg, border) = switch (tone) {
      PillTone.neutral => (c.surface, c.text, c.sep),
      PillTone.accent => (c.accentTint, c.accent, c.accentLine),
      PillTone.hint => (c.hintBg, c.hint, Colors.transparent),
      PillTone.success => (c.insBg, c.ins, Colors.transparent),
    };
    final iconColor = switch (tone) {
      PillTone.neutral => c.accent,
      PillTone.hint => c.hintIcon,
      _ => fg,
    };
    return Semantics(
      button: onTap != null,
      label: semanticLabel ?? label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          height: 44,
          child: Center(
            widthFactor: 1,
            child: Container(
              height: 32,
              padding: const EdgeInsets.only(left: 10, right: 12),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: border),
                gradient: progress == null
                    ? null
                    : LinearGradient(
                        colors: [c.accentTint, c.accentTint, c.surface, c.surface],
                        stops: [0, progress!, progress!, 1],
                      ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[Icon(icon, size: 15, color: iconColor), const SizedBox(width: 6)],
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: T.subhead.copyWith(
                        color: fg,
                        fontWeight: tone == PillTone.neutral ? FontWeight.w500 : FontWeight.w600,
                      ),
                    ),
                  ),
                  if (trailing != null)
                    Text(
                      ' · $trailing',
                      style: T.subhead.copyWith(color: c.text2, fontWeight: FontWeight.w500),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

enum AvatarState { idle, speaking, thinking }

/// Chatty's round avatar. Idle: gentle "breathing". Speaking / thinking: a soft pulsing ring.
class ChattyAvatar extends StatefulWidget {
  const ChattyAvatar({super.key, this.size = 40, this.state = AvatarState.idle});
  final double size;
  final AvatarState state;

  @override
  State<ChattyAvatar> createState() => _ChattyAvatarState();
}

class _ChattyAvatarState extends State<ChattyAvatar> with TickerProviderStateMixin {
  late final _ring = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat();
  late final _breathe = AnimationController(vsync: this, duration: const Duration(seconds: 2))..repeat(reverse: true);

  @override
  void dispose() {
    _ring.dispose();
    _breathe.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final img = ClipOval(
      child: Image.asset('assets/images/avatar.png', width: widget.size, height: widget.size, fit: BoxFit.cover),
    );
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: Listenable.merge([_ring, _breathe]),
        builder: (context, child) {
          if (widget.state == AvatarState.idle) {
            final s = 1 + 0.04 * Curves.easeInOut.transform(_breathe.value);
            return Transform.scale(scale: s, child: child);
          }
          final t = _ring.value;
          final color = widget.state == AvatarState.speaking ? c.accent : c.accentLine;
          return Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              Transform.scale(
                scale: 1 + 0.35 * t,
                child: Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: color.withValues(alpha: 0.6 * (1 - t)), width: 2),
                  ),
                ),
              ),
              Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: c.accentLine, width: 2),
                ),
              ),
              child!,
            ],
          );
        },
        child: img,
      ),
    );
  }
}

/// One of Chatty's animated stickers (Telegram .tgs = gzipped Lottie).
class Sticker extends StatelessWidget {
  const Sticker(this.name, {super.key, this.size = 120, this.repeat = false, this.semanticLabel});
  final String name;
  final double size;
  final bool repeat;

  /// What the sticker shows, for readers of the code. Stickers are decorative (the text next to
  /// them says the same), so VoiceOver skips them rather than read an English label in the RU UI.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Lottie.asset(
        'assets/stickers/$name.tgs',
        decoder: LottieComposition.decodeGZip,
        width: size,
        height: size,
        repeat: repeat,
        frameRate: FrameRate.max,
        errorBuilder: (_, _, _) => SizedBox(width: size, height: size),
      ),
    );
  }
}

/// Inline correction: removed words red + strikethrough, added words green + bold.
class DiffText extends StatelessWidget {
  const DiffText(this.segments, {super.key, this.style = T.body});
  final List<Segment> segments;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final spans = <InlineSpan>[];
    for (var i = 0; i < segments.length; i++) {
      final s = segments[i];
      if (s.text.isEmpty) continue;
      if (spans.isNotEmpty) spans.add(const TextSpan(text: ' '));
      spans.add(
        TextSpan(
          text: s.text,
          style: switch (s.type) {
            SegmentType.equal => null,
            SegmentType.del => TextStyle(
              color: c.del,
              backgroundColor: c.delBg,
              decoration: TextDecoration.lineThrough,
              decorationColor: c.del,
              decorationThickness: 1.5,
            ),
            SegmentType.ins => TextStyle(color: c.ins, backgroundColor: c.insBg, fontWeight: FontWeight.w600),
          },
          semanticsLabel: switch (s.type) {
            SegmentType.del => '${context.s.srRemoved} ${s.text}',
            SegmentType.ins => '${context.s.srAdded} ${s.text}',
            _ => null,
          },
        ),
      );
    }
    return Text.rich(
      TextSpan(children: spans),
      style: style.copyWith(color: c.text, height: 27 / 17),
    );
  }
}

/// Uppercase footnote label used above groups ("WHAT CHANGED", "PROFILE"…).
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.trailing, this.padding = const EdgeInsets.fromLTRB(4, 0, 4, 8)});
  final String text;
  final Widget? trailing;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Row(
        children: [
          Expanded(
            child: Text(
              text.toUpperCase(),
              style: T.footnote.copyWith(color: context.c.text3, fontWeight: FontWeight.w600, letterSpacing: 0.2),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Bottom sheet chrome: grabber, centered title, close button, scrollable body, pinned footer.
class SheetFrame extends StatelessWidget {
  const SheetFrame({
    super.key,
    required this.title,
    required this.children,
    this.titleIcon,
    this.footer,
    this.controller,
  });

  final String title;
  final IconData? titleIcon;
  final List<Widget> children;
  final Widget? footer;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      decoration: BoxDecoration(
        color: c.sheet,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(R.sheet)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 6),
          Container(
            width: 36,
            height: 5,
            decoration: BoxDecoration(color: c.fill2, borderRadius: BorderRadius.circular(3)),
          ),
          SizedBox(
            height: 50,
            width: double.infinity,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (titleIcon != null) ...[Icon(titleIcon, size: 18, color: c.hintIcon), const SizedBox(width: 6)],
                    Text(title, style: T.headline),
                  ],
                ),
                Positioned(
                  right: 10,
                  child: Semantics(
                    button: true,
                    label: context.s.close,
                    child: GestureDetector(
                      onTap: () => Navigator.of(context).maybePop(),
                      child: Container(
                        width: 44,
                        height: 44,
                        alignment: Alignment.center,
                        child: Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(color: c.fill, shape: BoxShape.circle),
                          child: Icon(CupertinoIcons.xmark, size: 14, color: c.text2),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Flexible(
            child: ListView(
              controller: controller,
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              children: children,
            ),
          ),
          if (footer != null)
            Padding(padding: EdgeInsets.fromLTRB(16, 4, 16, 12 + MediaQuery.of(context).padding.bottom), child: footer)
          else
            SizedBox(height: MediaQuery.of(context).padding.bottom),
        ],
      ),
    );
  }
}

Future<V?> showChattySheet<V>(BuildContext context, {required WidgetBuilder builder, double maxHeightFactor = 0.9}) {
  return showModalBottomSheet<V>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: context.c.scrim,
    constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * maxHeightFactor),
    builder: builder,
  );
}

/// A white rounded card (e1 shadow).
class CardBox extends StatelessWidget {
  const CardBox({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.color});
  final Widget child;
  final EdgeInsets padding;
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: padding,
    decoration: BoxDecoration(
      color: color ?? context.c.surface,
      borderRadius: BorderRadius.circular(R.card),
      boxShadow: context.c.e1,
    ),
    child: child,
  );
}

/// Full-screen error with the sad sticker.
class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.message, required this.onRetry, this.title});
  final String? title;
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Sticker('sad', size: 150, semanticLabel: 'Chatty looks sad'),
            const SizedBox(height: 12),
            Text(title ?? context.s.cantReachChatty, style: T.title2, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(
              message,
              style: T.subhead.copyWith(color: c.text2),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: 200,
              child: GradientButton(label: context.s.tryAgain, onPressed: onRetry, height: 50),
            ),
          ],
        ),
      ),
    );
  }
}

/// A short floating message. [above] is the height of a bar at the bottom of the screen that the
/// toast must not cover — the chat passes its composer, so the mic stays tappable.
void showToast(BuildContext context, String message, {double above = 0}) {
  final c = context.c;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message, style: T.subhead.copyWith(color: c.isDark ? c.bg : Colors.white)),
        behavior: SnackBarBehavior.floating,
        backgroundColor: c.isDark ? c.text : const Color(0xFF2A292F),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        margin: EdgeInsets.fromLTRB(16, 0, 16, 12 + above),
        duration: const Duration(seconds: 3),
      ),
    );
}

/// Whole calendar days from [a] to [b]. Not `difference().inDays`: the day after a
/// daylight-saving change is 23 hours long, which would make "yesterday" look like today.
int calendarDaysBetween(DateTime a, DateTime b) =>
    DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

/// Caps a field at [max] Unicode code points, the way the server (Python) counts length.
/// `maxLength` counts visible characters, so a flag emoji (2 code points) could slip past it.
class CodePointLimit extends TextInputFormatter {
  CodePointLimit(this.max);
  final int max;

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) =>
      newValue.text.runes.length <= max ? newValue : oldValue;
}
