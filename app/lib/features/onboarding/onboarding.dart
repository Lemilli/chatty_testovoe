import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/catalog.dart';
import '../../core/l10n.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../shared/pickers.dart';

/// Answers collected across the onboarding steps.
class OnboardingDraft extends ChangeNotifier {
  OnboardingDraft(this.nativeLanguage);
  String name = '';
  String nativeLanguage;
  Level? level;
  final List<String> interests = [];

  void update(VoidCallback f) {
    f();
    notifyListeners();
  }
}

/// Welcome → About you → Level → Interests, in a nested navigator (iOS swipe-back works between steps).
class OnboardingFlow extends ConsumerStatefulWidget {
  const OnboardingFlow({super.key});

  @override
  ConsumerState<OnboardingFlow> createState() => _OnboardingFlowState();
}

class _OnboardingFlowState extends ConsumerState<OnboardingFlow> {
  // Explanations default to the interface language; the About step lets the learner change it.
  late final _draft = OnboardingDraft(ref.read(appLangProvider).code);
  final _nav = GlobalKey<NavigatorState>();

  void _push(Widget page) => _nav.currentState!.push(CupertinoPageRoute(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    return NavigatorPopHandler(
      onPopWithResult: (_) => _nav.currentState?.maybePop(),
      child: Navigator(
        key: _nav,
        onGenerateRoute: (_) => CupertinoPageRoute(
          builder: (_) => WelcomeScreen(
            onStart: () => _push(
              AboutStep(
                draft: _draft,
                onNext: () => _push(
                  LevelStep(
                    draft: _draft,
                    onNext: () => _push(InterestsStep(draft: _draft)),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key, required this.onStart});
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final s = context.s;
    final lang = ref.watch(appLangProvider);
    // A one-screen hero: with the largest Dynamic Type sizes on an iPhone SE its text pushed the
    // button off the screen, so text grows only up to 125 % here (the steps after it grow fully).
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.25)),
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              const SizedBox(height: 10),
              SizedBox(
                height: 34,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const ChattyAvatar(size: 28),
                        const SizedBox(width: 8),
                        Text('Chatty', style: T.headline.copyWith(fontWeight: FontWeight.w700)),
                      ],
                    ),
                    // Beginners may not read English yet: let them switch the interface right away.
                    Positioned(
                      right: 16,
                      child: CupertinoSlidingSegmentedControl<AppLang>(
                        groupValue: lang,
                        backgroundColor: c.fill,
                        thumbColor: c.segmentThumb,
                        padding: const EdgeInsets.all(2),
                        children: {
                          for (final l in AppLang.values)
                            l: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 4),
                              child: Text(
                                l.code.toUpperCase(),
                                style: T.footnote.copyWith(
                                  color: c.text,
                                  fontWeight: l == lang ? FontWeight.w700 : FontWeight.w500,
                                ),
                              ),
                            ),
                        },
                        onValueChanged: (l) {
                          if (l != null) ref.read(appLangProvider.notifier).set(l);
                        },
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, box) {
                    // The picture gives way to the text and the button when space runs out.
                    if (box.maxHeight < 160) return const SizedBox.shrink();
                    final d = (box.maxHeight - 20).clamp(140.0, 344.0);
                    return Stack(
                      alignment: Alignment.topCenter,
                      children: [
                        Positioned(
                          top: 14,
                          child: Container(
                            width: d,
                            height: d,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: c.accentLine.withValues(alpha: 0.7)),
                            ),
                          ),
                        ),
                        Positioned(
                          top: 14 + d * 0.064,
                          child: Container(
                            width: d * 0.872,
                            height: d * 0.872,
                            decoration: BoxDecoration(shape: BoxShape.circle, color: c.pink),
                          ),
                        ),
                        Positioned(
                          top: 6,
                          child: Sticker('hi', size: d * 0.98, repeat: true, semanticLabel: 'Chatty waving hello'),
                        ),
                        // Bounded on both sides: with large text in Russian the rule pill grew past
                        // the left edge of the screen.
                        Positioned(
                          left: 20,
                          right: 20,
                          bottom: 6,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Container(
                                constraints: const BoxConstraints(maxWidth: 300),
                                padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
                                decoration: BoxDecoration(
                                  color: c.accentTint,
                                  borderRadius: const BorderRadius.only(
                                    topLeft: Radius.circular(R.bubble),
                                    topRight: Radius.circular(R.bubble),
                                    bottomLeft: Radius.circular(R.bubble),
                                    bottomRight: Radius.circular(R.tail),
                                  ),
                                  boxShadow: c.e2,
                                ),
                                child: const DiffText([
                                  Segment(SegmentType.equal, 'I'),
                                  Segment(SegmentType.del, 'visit'),
                                  Segment(SegmentType.ins, 'visited'),
                                  Segment(SegmentType.equal, 'Turkey last summer.'),
                                ]),
                              ),
                              const SizedBox(height: 8),
                              Container(
                                height: 30,
                                padding: const EdgeInsets.only(left: 10, right: 12),
                                decoration: BoxDecoration(
                                  color: c.surface,
                                  borderRadius: BorderRadius.circular(15),
                                  boxShadow: c.e2,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(CupertinoIcons.book, size: 15, color: c.accent),
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          s.welcomeRule,
                                          maxLines: 1,
                                          style: T.subhead.copyWith(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                            color: c.accent,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(28, 14, 28, 0),
                child: Column(
                  children: [
                    Text(
                      s.welcomeTitle,
                      textAlign: TextAlign.center,
                      style: T.title1.copyWith(fontSize: 30, height: 36 / 30, letterSpacing: -0.6),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      s.welcomeSubtitle,
                      textAlign: TextAlign.center,
                      style: T.body.copyWith(color: c.text2, height: 24 / 17),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 26, 16, 8),
                child: Column(
                  children: [
                    GradientButton(label: s.getStarted, onPressed: onStart),
                    const SizedBox(height: 10),
                    Text(s.setupTime, style: T.footnote.copyWith(color: c.text3)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Top bar shared by the three steps: back chevron + 3-segment progress + "N of 3".
class _StepHeader extends StatelessWidget {
  const _StepHeader({required this.step});
  final int step;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return SizedBox(
      height: 52,
      child: Row(
        children: [
          Semantics(
            button: true,
            label: context.s.back,
            child: GestureDetector(
              onTap: () => Navigator.of(context).maybePop(),
              child: SizedBox(width: 44, height: 44, child: Icon(CupertinoIcons.chevron_back, color: c.accent)),
            ),
          ),
          const SizedBox(width: 4),
          for (var i = 1; i <= 3; i++) ...[
            Expanded(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                height: 4,
                decoration: BoxDecoration(
                  color: i <= step ? c.accent : c.fill2,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            if (i < 3) const SizedBox(width: 6),
          ],
          const SizedBox(width: 14),
          Text(
            context.s.stepOf(step, 3),
            style: T.footnote.copyWith(color: c.text3, fontWeight: FontWeight.w600),
          ),
          const SizedBox(width: 16),
        ],
      ),
    );
  }
}

class _StepScaffold extends StatelessWidget {
  const _StepScaffold({required this.step, required this.children, required this.footer});
  final int step;
  final List<Widget> children;
  final Widget footer;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            _StepHeader(step: step),
            Expanded(
              child: ListView(
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                children: children,
              ),
            ),
            Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 8), child: footer),
          ],
        ),
      ),
    );
  }
}

class AboutStep extends StatefulWidget {
  const AboutStep({super.key, required this.draft, required this.onNext});
  final OnboardingDraft draft;
  final VoidCallback onNext;

  @override
  State<AboutStep> createState() => _AboutStepState();
}

class _AboutStepState extends State<AboutStep> {
  late final _name = TextEditingController(text: widget.draft.name);
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _name.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _next() {
    FocusScope.of(context).unfocus();
    widget.draft.update(() => widget.draft.name = _name.text.trim());
    widget.onNext();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = context.s;
    final d = widget.draft;
    return ListenableBuilder(
      listenable: Listenable.merge([d, _name]),
      builder: (context, _) {
        return _StepScaffold(
          step: 1,
          footer: GradientButton(label: s.continueLabel, onPressed: _name.text.trim().isEmpty ? null : _next),
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const ChattyAvatar(size: 36),
                const SizedBox(width: 8),
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: c.fill,
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(R.tail),
                        topRight: Radius.circular(18),
                        bottomLeft: Radius.circular(18),
                        bottomRight: Radius.circular(18),
                      ),
                    ),
                    child: Text(s.aboutBubble, style: T.subhead.copyWith(height: 21 / 15)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(s.whatsYourName, style: _h1),
            ),
            const SizedBox(height: 16),
            AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(R.input + 2),
                border: Border.all(color: _focus.hasFocus ? c.accent : c.sep, width: _focus.hasFocus ? 1.5 : 1),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.yourName, style: T.footnote.copyWith(color: c.text3, fontSize: 12)),
                  TextField(
                    controller: _name,
                    focusNode: _focus,
                    autofocus: d.name.isEmpty,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.done,
                    maxLength: 40,
                    inputFormatters: [FilteringTextInputFormatter.deny(RegExp(r'[\n\t]')), CodePointLimit(40)],
                    style: T.body.copyWith(height: 1.3),
                    decoration: InputDecoration(
                      isDense: true,
                      border: InputBorder.none,
                      counterText: '',
                      contentPadding: const EdgeInsets.only(top: 2, bottom: 6),
                      hintText: s.namePlaceholder,
                    ),
                    onSubmitted: (_) => _name.text.trim().isEmpty ? null : _next(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 28),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(s.explanationsIn, style: T.title3.copyWith(letterSpacing: -0.3)),
            ),
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(s.explanationsInHint, style: T.subhead.copyWith(color: c.text2)),
            ),
            const SizedBox(height: 12),
            GroupedList(
              children: [
                for (final l in explanationLanguages)
                  ListRow(
                    title: l.nativeName,
                    trailing: d.nativeLanguage == l.code
                        ? Icon(CupertinoIcons.checkmark_alt, color: c.accent, size: 20)
                        : null,
                    onTap: () => d.update(() => d.nativeLanguage = l.code),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

const _h1 = TextStyle(fontSize: 28, height: 34 / 28, fontWeight: FontWeight.w700, letterSpacing: -0.5);

class LevelStep extends StatelessWidget {
  const LevelStep({super.key, required this.draft, required this.onNext});
  final OnboardingDraft draft;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return ListenableBuilder(
      listenable: draft,
      builder: (context, _) => _StepScaffold(
        step: 2,
        footer: GradientButton(label: context.s.continueLabel, onPressed: draft.level == null ? null : onNext),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(context.s.levelTitle, style: _h1),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(context.s.levelSubtitle(draft.name), style: T.body.copyWith(color: c.text2)),
          ),
          const SizedBox(height: 20),
          LevelCards(selected: draft.level, onSelect: (l) => draft.update(() => draft.level = l)),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(CupertinoIcons.arrow_2_circlepath, size: 14, color: c.text3),
              const SizedBox(width: 6),
              Flexible(
                child: Text(context.s.changeAnytime, style: T.footnote.copyWith(color: c.text3)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class InterestsStep extends ConsumerStatefulWidget {
  const InterestsStep({super.key, required this.draft});
  final OnboardingDraft draft;

  @override
  ConsumerState<InterestsStep> createState() => _InterestsStepState();
}

class _InterestsStepState extends ConsumerState<InterestsStep> {
  bool _saving = false;

  Future<void> _finish() async {
    final d = widget.draft;
    setState(() => _saving = true);
    try {
      ref.read(pendingChatProvider.notifier).set(d.interests.first);
      await ref
          .read(profileProvider.notifier)
          .create(
            User(
              name: d.name,
              nativeLanguage: d.nativeLanguage,
              level: d.level ?? Level.intermediate,
              interests: List.of(d.interests),
              settings: const UserSettings(),
            ),
          );
    } catch (e) {
      ref.read(pendingChatProvider.notifier).set(null);
      if (mounted) {
        setState(() => _saving = false);
        // Above the footer, so the message doesn't hide the button to try again.
        showToast(context, context.s.error(e), above: 76);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = context.s;
    final d = widget.draft;
    return ListenableBuilder(
      listenable: d,
      builder: (context, _) {
        final first = d.interests.isEmpty ? null : topicById(d.interests.first);
        return _StepScaffold(
          step: 3,
          footer: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (first != null) ...[
                CardBox(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      const ChattyAvatar(size: 32),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: s.firstUp(s.topicTitle(first.id)),
                                style: const TextStyle(fontWeight: FontWeight.w600),
                              ),
                              TextSpan(
                                text: s.switchTopicsLater,
                                style: TextStyle(color: c.text2),
                              ),
                            ],
                          ),
                          style: T.subhead,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              GradientButton(
                label: s.startFirstConversation,
                loading: _saving,
                onPressed: d.interests.isEmpty ? null : _finish,
              ),
              const SizedBox(height: 8),
              Text(
                d.interests.isEmpty ? s.pickAtLeastOne : s.selectedCount(d.interests.length),
                style: T.footnote.copyWith(color: c.text3),
              ),
            ],
          ),
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(s.interestsTitle, style: _h1),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(s.interestsSubtitle, style: T.body.copyWith(color: c.text2)),
            ),
            const SizedBox(height: 20),
            InterestChips(
              selected: d.interests,
              onToggle: (id) => d.update(() => d.interests.contains(id) ? d.interests.remove(id) : d.interests.add(id)),
            ),
          ],
        );
      },
    );
  }
}
