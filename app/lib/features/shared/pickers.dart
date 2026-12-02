import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/catalog.dart';
import '../../core/l10n.dart';
import '../../core/models.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

/// iOS inset-grouped list: a rounded card with hairline separators between rows.
class GroupedList extends StatelessWidget {
  const GroupedList({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(R.card), boxShadow: c.e1),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0)
              Padding(
                padding: const EdgeInsets.only(left: 16),
                child: Divider(height: 0.5, thickness: 0.5, color: c.sep),
              ),
            children[i],
          ],
        ],
      ),
    );
  }
}

class ListRow extends StatelessWidget {
  const ListRow({
    super.key,
    required this.title,
    this.subtitle,
    this.value,
    this.icon,
    this.trailing,
    this.onTap,
    this.chevron = false,
    this.titleColor,
    this.iconColor,
  });

  final String title;
  final String? subtitle;
  final String? value;
  final IconData? icon;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool chevron;
  final Color? titleColor;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        highlightColor: c.fill,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 50),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                if (icon != null) ...[
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: (iconColor ?? c.accent).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(icon, size: 17, color: iconColor ?? c.accent),
                  ),
                  const SizedBox(width: 12),
                ],
                // A short value ("Русский", "Средний · B1") is never cut: the title wraps instead.
                // ("Объяснять ошибки на · Русск…" on an iPhone SE.)
                if (value != null && value!.characters.length <= 14) ...[
                  Expanded(
                    child: Text(
                      title,
                      style: T.body.copyWith(color: titleColor ?? c.text, height: 22 / 17),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(value!, style: T.body.copyWith(color: c.text2), maxLines: 1),
                ]
                // A long value (a name, several interests): the title keeps its natural width and the
                // value takes the rest, truncating if needed. Without a value, the title takes the row.
                else if (value != null) ...[
                  // Capped so a long title (large Dynamic Type, a long translation) wraps instead of overflowing.
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.5),
                    child: Text(
                      title,
                      style: T.body.copyWith(color: titleColor ?? c.text, height: 22 / 17),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      value!,
                      textAlign: TextAlign.right,
                      style: T.body.copyWith(color: c.text2),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ] else
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(text: title),
                          if (subtitle != null)
                            TextSpan(
                              text: ' · $subtitle',
                              style: TextStyle(color: c.text2),
                            ),
                        ],
                      ),
                      style: T.body.copyWith(color: titleColor ?? c.text, height: 22 / 17),
                    ),
                  ),
                if (trailing != null) ...[const SizedBox(width: 8), trailing!],
                if (chevron) ...[
                  const SizedBox(width: 6),
                  Icon(CupertinoIcons.chevron_forward, size: 16, color: c.text3),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Four selectable level cards with a "Sounds like" example.
class LevelCards extends StatelessWidget {
  const LevelCards({super.key, required this.selected, required this.onSelect});
  final Level? selected;
  final ValueChanged<Level> onSelect;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = context.s;
    return Column(
      children: [
        for (final l in Level.values) ...[
          Semantics(
            selected: l == selected,
            button: true,
            label: '${s.levelTitle_(l)}, ${l.cefr}',
            child: GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                onSelect(l);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.fromLTRB(14, 14, 16, 14),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(R.card),
                  border: Border.all(color: l == selected ? c.accent : Colors.transparent, width: 1.5),
                  boxShadow: c.e1,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: l == selected ? c.accent : Colors.transparent,
                          border: Border.all(color: l == selected ? c.accent : c.fill2, width: 1.5),
                        ),
                        child: l == selected
                            ? const Icon(CupertinoIcons.checkmark_alt, size: 14, color: Colors.white)
                            : null,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(child: Text(s.levelTitle_(l), style: T.headline)),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: c.accentTint,
                                  borderRadius: BorderRadius.circular(R.tag),
                                ),
                                child: Text(l.cefr, style: T.caption.copyWith(color: c.accent)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(text: s.soundsLike),
                                TextSpan(
                                  text: l.sample,
                                  style: TextStyle(color: c.text),
                                ),
                              ],
                            ),
                            style: T.subhead.copyWith(color: c.text2, height: 20 / 15),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class InterestChips extends StatelessWidget {
  const InterestChips({super.key, required this.selected, required this.onToggle});
  final List<String> selected;
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Wrap(
      spacing: 8,
      runSpacing: 10,
      children: [
        for (final t in topics)
          Semantics(
            selected: selected.contains(t.id),
            button: true,
            label: context.s.topicTitle(t.id),
            child: GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                onToggle(t.id);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                height: 40,
                padding: const EdgeInsets.only(left: 12, right: 14),
                decoration: BoxDecoration(
                  color: selected.contains(t.id) ? c.accentTint : c.surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: selected.contains(t.id) ? c.accent : c.sep, width: 1.5),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      selected.contains(t.id) ? CupertinoIcons.checkmark_alt : t.icon,
                      size: 16,
                      color: selected.contains(t.id) ? c.accent : c.text2,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      context.s.topicTitle(t.id),
                      style: T.callout.copyWith(
                        color: selected.contains(t.id) ? c.accent : c.text,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// A small sheet with a checkmarked list of options; returns the chosen value.
Future<V?> pickOne<V>(
  BuildContext context, {
  required String title,
  required List<(V, String)> options,
  required V selected,
}) {
  return showChattySheet<V>(
    context,
    builder: (context) {
      final c = context.c;
      return SheetFrame(
        title: title,
        children: [
          GroupedList(
            children: [
              for (final (value, label) in options)
                ListRow(
                  title: label,
                  trailing: value == selected ? Icon(CupertinoIcons.checkmark_alt, color: c.accent, size: 20) : null,
                  onTap: () => Navigator.of(context).pop(value),
                ),
            ],
          ),
        ],
      );
    },
  );
}

/// Language for explanations, translations and word cards (Russian or English).
Future<String?> pickLanguage(BuildContext context, {required String selected}) => pickOne<String>(
  context,
  title: context.s.explanationsIn,
  options: [for (final l in explanationLanguages) (l.code, l.nativeName)],
  selected: selected,
);

Future<AppLang?> pickAppLanguage(BuildContext context, {required AppLang selected}) => pickOne<AppLang>(
  context,
  title: context.s.appLanguage,
  options: [for (final l in AppLang.values) (l, l.nativeName)],
  selected: selected,
);

Future<Level?> pickLevel(BuildContext context, {required Level selected}) {
  return showChattySheet<Level>(
    context,
    builder: (context) => SheetFrame(
      title: context.s.level,
      children: [LevelCards(selected: selected, onSelect: (l) => Navigator.of(context).pop(l))],
    ),
  );
}

Future<List<String>?> pickInterests(BuildContext context, {required List<String> selected}) {
  final current = List.of(selected);
  return showChattySheet<List<String>>(
    context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => SheetFrame(
        title: context.s.interests,
        footer: GradientButton(
          label: context.s.save,
          onPressed: current.isEmpty ? null : () => Navigator.of(context).pop(current),
        ),
        children: [
          InterestChips(
            selected: current,
            onToggle: (id) => setState(() => current.contains(id) ? current.remove(id) : current.add(id)),
          ),
        ],
      ),
    ),
  );
}

Future<String?> editName(BuildContext context, {required String initial}) {
  final ctl = TextEditingController(text: initial);
  return showChattySheet<String>(
    context,
    builder: (context) {
      final c = context.c;
      return Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: StatefulBuilder(
          builder: (context, setState) => SheetFrame(
            title: context.s.yourName,
            footer: GradientButton(
              label: context.s.save,
              onPressed: ctl.text.trim().isEmpty ? null : () => Navigator.of(context).pop(ctl.text.trim()),
            ),
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(R.input + 2),
                  border: Border.all(color: c.accent, width: 1.5),
                ),
                child: TextField(
                  controller: ctl,
                  autofocus: true,
                  maxLength: 40,
                  inputFormatters: [CodePointLimit(40)],
                  textCapitalization: TextCapitalization.words,
                  style: T.body,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(border: InputBorder.none, counterText: ''),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
