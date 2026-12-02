import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/voice.dart';
import '../../core/widgets.dart';

/// Shown when the learner taps the mic but iOS won't let Chatty listen.
///
/// - [MicAccess.denied]: the learner said no earlier. iOS never shows its prompt twice, so the only
///   way back is Settings → Chatty; the sheet explains it in three steps and opens that page.
/// - [MicAccess.restricted]: Screen Time or a device profile blocks it; nothing to open, type instead.
///
/// Returns true when the learner chose to type instead.
Future<bool> showMicAccessSheet(BuildContext context, {required MicAccess access, required SpeechInput input}) async {
  final typed = await showChattySheet<bool>(
    context,
    maxHeightFactor: 0.85,
    builder: (_) => MicAccessSheet(access: access, onOpenSettings: input.openSettings),
  );
  return typed ?? false;
}

class MicAccessSheet extends StatelessWidget {
  const MicAccessSheet({super.key, required this.access, required this.onOpenSettings});
  final MicAccess access;
  final Future<void> Function() onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = context.s;
    final restricted = access == MicAccess.restricted;
    final typeInstead = TextButton(
      onPressed: () => Navigator.of(context).pop(true),
      style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48)),
      child: Text(s.typeInstead, style: T.headline.copyWith(color: c.accent)),
    );

    return SheetFrame(
      title: s.microphone,
      footer: restricted
          ? GradientButton(label: s.typeInstead, onPressed: () => Navigator.of(context).pop(true))
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                GradientButton(
                  label: s.openSettings,
                  icon: CupertinoIcons.settings,
                  onPressed: () {
                    Navigator.of(context).pop(false);
                    onOpenSettings();
                  },
                ),
                typeInstead,
              ],
            ),
      children: [
        const Center(child: Sticker('sad', size: 120, semanticLabel: 'Chatty looks sad')),
        const SizedBox(height: 4),
        Text(restricted ? s.micRestrictedTitle : s.micSheetTitle, style: T.title2, textAlign: TextAlign.center),
        const SizedBox(height: 8),
        Text(
          restricted ? s.micRestrictedBody : s.micSheetBody,
          style: T.body.copyWith(color: c.text2),
          textAlign: TextAlign.center,
        ),
        if (!restricted) ...[
          const SizedBox(height: 18),
          CardBox(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < s.micSteps.length; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 24,
                          height: 24,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: c.accentTint, shape: BoxShape.circle),
                          child: Text('${i + 1}', style: T.caption.copyWith(color: c.accent)),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(top: 1),
                            child: Text(s.micSteps[i], style: T.body.copyWith(height: 22 / 17)),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(CupertinoIcons.lock, size: 13, color: c.text3),
              const SizedBox(width: 5),
              Flexible(
                child: Text(s.micListensOnly, style: T.footnote.copyWith(color: c.text3)),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
