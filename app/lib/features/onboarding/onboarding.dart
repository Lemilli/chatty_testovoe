import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/catalog.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../shared/pickers.dart';

/// Answers collected across the onboarding steps.
class OnboardingDraft extends ChangeNotifier {
  String name = '';
  String nativeLanguage = 'ru';
  Level? level;
  final List<String> interests = [];

  void update(VoidCallback f) {
    f();
    notifyListeners();
  }
}

/// Welcome → About you → Level → Interests, in a nested navigator (iOS swipe-back works between steps).
class OnboardingFlow extends StatefulWidget {
  const OnboardingFlow({super.key});

  @override
  State<OnboardingFlow> createState() => _OnboardingFlowState();
}

class _OnboardingFlowState extends State<OnboardingFlow> {
  final _draft = OnboardingDraft();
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
            onStart: () => _push(AboutStep(
              draft: _draft,
              onNext: () => _push(LevelStep(
                draft: _draft,
                onNext: () => _push(InterestsStep(draft: _draft)),
              )),
            )),
          ),
        ),
      ),
    );
  }
}

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key, required this.onStart});
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const ChattyAvatar(size: 28),
                const SizedBox(width: 8),
                Text('Chatty', style: T.headline.copyWith(fontWeight: FontWeight.w700)),
              ],
            ),
            Expanded(
              child: LayoutBuilder(builder: (context, box) {
                final d = (box.maxHeight - 20).clamp(200.0, 344.0);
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
                    Positioned(top: 6, child: Sticker('hi', size: d * 0.98, repeat: true, semanticLabel: 'Chatty waving hello')),
                    Positioned(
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
                                color: c.surface, borderRadius: BorderRadius.circular(15), boxShadow: c.e2),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(CupertinoIcons.book, size: 15, color: c.accent),
                                const SizedBox(width: 6),
                                Text('Past Simple — the trip is over',
                                    style: T.subhead.copyWith(fontSize: 14, fontWeight: FontWeight.w600, color: c.accent)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              }),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 14, 28, 0),
              child: Column(
                children: [
                  Text('Speak English with an AI tutor that corrects you gently',
                      textAlign: TextAlign.center, style: T.title1.copyWith(fontSize: 30, height: 36 / 30, letterSpacing: -0.6)),
                  const SizedBox(height: 12),
                  Text('Low-pressure practice, 5–10 minutes a day. Every mistake becomes a one-tap lesson.',
                      textAlign: TextAlign.center, style: T.body.copyWith(color: c.text2, height: 24 / 17)),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 26, 16, 8),
              child: Column(
                children: [
                  GradientButton(label: 'Get started', onPressed: onStart),
                  const SizedBox(height: 10),
                  Text('Takes about a minute to set up', style: T.footnote.copyWith(color: c.text3)),
                ],
              ),
            ),
          ],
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
            label: 'Back',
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
          Text('$step of 3', style: T.footnote.copyWith(color: c.text3, fontWeight: FontWeight.w600)),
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

  Future<void> _pickMore() async {
    final code = await pickLanguage(context, selected: widget.draft.nativeLanguage);
    if (code != null) widget.draft.update(() => widget.draft.nativeLanguage = code);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final d = widget.draft;
    return ListenableBuilder(
      listenable: Listenable.merge([d, _name]),
      builder: (context, _) {
        final selectedExtra = featuredLanguages.every((l) => l.code != d.nativeLanguage);
        final langs = [...featuredLanguages, if (selectedExtra) languageByCode(d.nativeLanguage)];
        return _StepScaffold(
          step: 1,
          footer: GradientButton(label: 'Continue', onPressed: _name.text.trim().isEmpty ? null : _next),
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
                    child: Text('Nice to meet you! A few quick questions so I can tailor our chats.',
                        style: T.subhead.copyWith(height: 21 / 15)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            const Padding(padding: EdgeInsets.symmetric(horizontal: 4), child: Text('What should I call you?', style: _h1)),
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
                  Text('Your name', style: T.footnote.copyWith(color: c.text3, fontSize: 12)),
                  TextField(
                    controller: _name,
                    focusNode: _focus,
                    autofocus: d.name.isEmpty,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.done,
                    maxLength: 40,
                    inputFormatters: [FilteringTextInputFormatter.deny(RegExp(r'[\n\t]'))],
                    style: T.body.copyWith(height: 1.3),
                    decoration: const InputDecoration(
                      isDense: true,
                      border: InputBorder.none,
                      counterText: '',
                      contentPadding: EdgeInsets.only(top: 2, bottom: 6),
                      hintText: 'e.g. Alibek',
                    ),
                    onSubmitted: (_) => _name.text.trim().isEmpty ? null : _next(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 28),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text('Your native language', style: T.title3.copyWith(letterSpacing: -0.3)),
            ),
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text('Explanations and translations will be in this language.',
                  style: T.subhead.copyWith(color: c.text2)),
            ),
            const SizedBox(height: 12),
            GroupedList(children: [
              for (final l in langs)
                ListRow(
                  title: l.name,
                  subtitle: l.nativeName,
                  trailing: d.nativeLanguage == l.code ? Icon(CupertinoIcons.checkmark_alt, color: c.accent, size: 20) : null,
                  onTap: () => d.update(() => d.nativeLanguage = l.code),
                ),
              ListRow(title: 'More languages', titleColor: c.accent, chevron: true, onTap: _pickMore),
            ]),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Text('Pick it even if your phone is set to English.', style: T.footnote.copyWith(color: c.text3)),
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
        footer: GradientButton(label: 'Continue', onPressed: draft.level == null ? null : onNext),
        children: [
          const Padding(padding: EdgeInsets.symmetric(horizontal: 4), child: Text('What’s your English level?', style: _h1)),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text('Pick the one that sounds most like you, ${draft.name}.', style: T.body.copyWith(color: c.text2)),
          ),
          const SizedBox(height: 20),
          LevelCards(selected: draft.level, onSelect: (l) => draft.update(() => draft.level = l)),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(CupertinoIcons.arrow_2_circlepath, size: 14, color: c.text3),
              const SizedBox(width: 6),
              Text('You can change this anytime.', style: T.footnote.copyWith(color: c.text3)),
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
      await ref.read(profileProvider.notifier).create(User(
            name: d.name,
            nativeLanguage: d.nativeLanguage,
            level: d.level ?? Level.intermediate,
            interests: List.of(d.interests),
            settings: const UserSettings(),
          ));
    } catch (e) {
      ref.read(pendingChatProvider.notifier).set(null);
      if (mounted) {
        setState(() => _saving = false);
        showToast(context, '$e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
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
                          TextSpan(children: [
                            TextSpan(text: 'First up: ${first.title}. ', style: const TextStyle(fontWeight: FontWeight.w600)),
                            TextSpan(text: 'You can switch topics anytime from Home.', style: TextStyle(color: c.text2)),
                          ]),
                          style: T.subhead,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              GradientButton(
                label: 'Start my first conversation',
                loading: _saving,
                onPressed: d.interests.isEmpty ? null : _finish,
              ),
              const SizedBox(height: 8),
              Text(d.interests.isEmpty ? 'Pick at least one' : '${d.interests.length} selected',
                  style: T.footnote.copyWith(color: c.text3)),
            ],
          ),
          children: [
            const Padding(
                padding: EdgeInsets.symmetric(horizontal: 4), child: Text('What do you like to talk about?', style: _h1)),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text('Pick at least one. Chatty will bring these up in your conversations.',
                  style: T.body.copyWith(color: c.text2)),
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
