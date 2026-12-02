import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/l10n.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/speech.dart';
import '../../core/voice.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../home/home_screen.dart' show topicLine;
import '../shared/pickers.dart';
import '../shared/mic_access.dart';
import 'bubbles.dart';
import 'chat_controller.dart';
import 'sheets.dart';

/// The server's limit for one message (in Unicode code points, as Python counts them).
const maxMessageLength = 1000;

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key, this.conversationId, this.topicId});

  /// Open an existing conversation…
  final String? conversationId;

  /// …or start a new one on this topic (null = free talk).
  final String? topicId;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  late final ChatController _chat = ChatController(
    ref.read(apiProvider),
    conversationId: widget.conversationId,
    topicId: widget.topicId,
  );
  late final Tts _tts;
  final _text = TextEditingController();
  final _scroll = ScrollController();
  final _translated = <String>{};
  final _composerKey = GlobalKey<_ComposerState>();

  void _toast(String message) => showToast(context, message, above: _composerKey.currentContext?.size?.height ?? 0);
  bool _fromVoice = false;
  bool _showJump = false;
  ({String messageId, String word})? _lookup;

  User? get _user => ref.read(profileProvider).value;

  @override
  void initState() {
    super.initState();
    _tts = ref.read(ttsProvider); // read once: ref is unusable in dispose()
    _scroll.addListener(() {
      final show = _scroll.hasClients && _scroll.offset > 240;
      if (show != _showJump) setState(() => _showJump = show);
    });
    _text.addListener(() {
      if (_text.text.isEmpty && _fromVoice) setState(() => _fromVoice = false);
    });
    _load();
  }

  Future<void> _load() async {
    final opening = await _chat.load();
    if (opening != null && mounted) _autoplay(opening);
  }

  @override
  void dispose() {
    _tts.stop();
    _chat.dispose();
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _autoplay(Message m) {
    // Not after leaving the chat, and not over the learner's own voice while they dictate.
    if (!mounted || (_composerKey.currentState?.recording ?? false)) return;
    final u = _user;
    if (u != null && u.settings.autoplay) _tts.speak(m.id, m.text, u.settings.speechRate);
  }

  Future<void> _send(String raw, {String? input}) async {
    final text = raw.trim();
    if (text.isEmpty || !_chat.canSend) return;
    HapticFeedback.lightImpact();
    final mode = input ?? (_fromVoice ? 'voice' : 'text');
    if (input == null) {
      // Sent from the field. A tapped quick reply leaves a half-typed draft alone.
      _text.clear();
      setState(() => _fromVoice = false);
    }
    _jumpToBottom();
    final r = await _chat.send(text, input: mode);
    _handleResult(r);
  }

  void _handleResult(({Message? reply, Object? error}) r) {
    if (!mounted) return; // the reply arrived after the learner left the chat
    if (r.reply != null && computeMilestones(_chat.messages).containsKey(r.reply!.id)) {
      HapticFeedback.mediumImpact(); // a milestone card just appeared
    }
    if (r.reply != null) {
      _autoplay(r.reply!);
    } else if (r.error != null && !_chat.offline) {
      _toast(context.s.error(r.error!));
    }
  }

  void _jumpToBottom() {
    if (_scroll.hasClients) _scroll.animateTo(0, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
  }

  void _insert(String text, {bool replace = false, bool focus = false}) {
    if (!mounted) return;
    final current = _text.text;
    var next = replace || current.trim().isEmpty ? text : '${current.trimRight()} $text';
    // Setting the value directly bypasses the field's maxLength, and the server rejects longer
    // messages, so a long dictation would otherwise fail on every retry.
    if (next.runes.length > maxMessageLength) next = String.fromCharCodes(next.runes.take(maxMessageLength));
    _text.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
    if (focus) _composerKey.currentState?.focus();
  }

  void _openExplain(Message m) {
    showChattySheet(
      context,
      builder: (_) => ExplainSheet(
        message: m,
        nativeLanguage: _user?.nativeLanguage ?? 'ru',
        onUse: (t) => _insert(t, replace: true),
        onAsk: (q) => _chat.askFollowUp(m.id, q),
      ),
    );
  }

  void _openHint(Hint hint) {
    showChattySheet(
      context,
      maxHeightFactor: 0.75,
      builder: (_) => HintSheet(
        hint: hint,
        onInsert: (t, {replace = false}) => _insert(t, replace: replace, focus: true),
      ),
    );
  }

  Future<void> _openWord(Message m, String word) async {
    final sentences = m.text.split(RegExp(r'(?<=[.!?])\s+'));
    final sentence = sentences.firstWhere(
      (s) => RegExp('\\b${RegExp.escape(word)}\\b', caseSensitive: false).hasMatch(s),
      orElse: () => m.text,
    );
    setState(() => _lookup = (messageId: m.id, word: word));
    await showChattySheet(
      context,
      maxHeightFactor: 0.8,
      builder: (_) => WordSheet(word: word, context: sentence.trim()),
    );
    if (mounted) setState(() => _lookup = null);
  }

  Future<void> _menu() async {
    final s = context.s;
    final action = await showCupertinoModalPopup<String>(
      context: context,
      builder: (context) => CupertinoActionSheet(
        actions: [
          CupertinoActionSheetAction(onPressed: () => Navigator.pop(context, 'level'), child: Text(s.changeLevel)),
          CupertinoActionSheetAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(context, 'delete'),
            child: Text(s.deleteConversation),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(onPressed: () => Navigator.pop(context), child: Text(s.cancel)),
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'level') {
      final user = _user;
      if (user == null) return;
      final level = await pickLevel(context, selected: user.level);
      if (level == null || level == user.level || !mounted) return;
      try {
        await ref.read(profileProvider.notifier).patch(user.copyWith(level: level), {'level': level.id});
        if (mounted) _toast(s.levelChanged(s.levelTitle_(level)));
      } catch (e) {
        if (mounted) _toast(s.error(e));
      }
    } else if (action == 'delete') {
      final ok = await showCupertinoDialog<bool>(
        context: context,
        builder: (context) => CupertinoAlertDialog(
          title: Text(s.deleteConversationTitle),
          content: Text(s.deleteConversationBody),
          actions: [
            CupertinoDialogAction(onPressed: () => Navigator.pop(context, false), child: Text(s.cancel)),
            CupertinoDialogAction(
              isDestructiveAction: true,
              onPressed: () => Navigator.pop(context, true),
              child: Text(s.delete),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
      try {
        await _chat.deleteConversation();
        if (mounted) Navigator.of(context).pop();
      } catch (e) {
        if (mounted) _toast(s.error(e));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final tts = ref.watch(ttsProvider);
    final rate = ref.watch(profileProvider).value?.settings.speechRate ?? SpeechRate.normal;

    return ListenableBuilder(
      listenable: _chat,
      builder: (context, _) {
        final speaking = tts.playingId != null && _chat.messages.any((m) => m.id == tts.playingId);
        final avatarState = speaking
            ? AvatarState.speaking
            : (_chat.thinking || (_chat.loading && _chat.isNew))
            ? AvatarState.thinking
            : AvatarState.idle;
        final lastTutor = _chat.lastTutor;
        final canHint =
            !_chat.loading &&
            !_chat.thinking &&
            lastTutor?.hint != null &&
            _chat.messages.isNotEmpty &&
            !_chat.messages.last.isUser;

        return Scaffold(
          body: Column(
            children: [
              _Header(
                topicId: _chat.conversation?.topicId ?? widget.topicId,
                isFree: (_chat.conversation?.topicId ?? widget.topicId) == null,
                avatarState: avatarState,
                onMenu: _chat.conversation == null ? null : _menu,
              ),
              Expanded(
                child: Stack(
                  children: [
                    Positioned.fill(child: _body(c, tts, rate)),
                    if (_chat.offline) Positioned(left: 16, right: 16, top: 10, child: _OfflineBanner()),
                    if (_showJump)
                      Positioned(
                        right: 16,
                        bottom: 8,
                        child: GestureDetector(
                          onTap: _jumpToBottom,
                          child: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(color: c.surface, shape: BoxShape.circle, boxShadow: c.e2),
                            child: Icon(CupertinoIcons.chevron_down, size: 18, color: c.text),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              _Composer(
                key: _composerKey,
                controller: _text,
                fromVoice: _fromVoice,
                canSend: _chat.canSend,
                enabled: _chat.conversation != null,
                hint: canHint ? lastTutor!.hint : null,
                onHint: _openHint,
                onSend: () => _send(_text.text),
                onVoiceText: (t) {
                  if (!mounted) return;
                  _insert(t);
                  setState(() => _fromVoice = true);
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _body(ChattyColors c, Tts tts, SpeechRate rate) {
    if (_chat.loadError != null) {
      return ErrorView(
        title: _chat.isNew ? context.s.couldntStartChat : context.s.couldntOpenChat,
        message: context.s.error(_chat.loadError!),
        onRetry: _load,
      );
    }
    if (_chat.loading && !_chat.isNew) return const Center(child: CupertinoActivityIndicator());

    // Every item has a stable key so that, in this reversed list, adding a message doesn't
    // rebuild the rows above it (stickers would replay, sheets would lose their anchors).
    final items = <(Key, Widget)>[];
    const hiSticker = Padding(
      padding: EdgeInsets.only(left: 24),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Sticker('hi', size: 140, semanticLabel: 'Chatty waves hello'),
      ),
    );
    final msgs = _chat.messages;
    final milestones = computeMilestones(msgs);
    DateTime? prev;
    for (var i = 0; i < msgs.length; i++) {
      final m = msgs[i];
      final id = m.clientId ?? m.id;
      if (prev == null || m.createdAt.difference(prev).inMinutes >= 60) {
        items.add((ValueKey('sep-$id'), _separator(m.createdAt)));
      }
      prev = m.createdAt;
      if (i == 0 && !m.isUser) items.add((const ValueKey('hi'), hiSticker));
      if (m.isUser) {
        items.add((
          ValueKey('msg-$id'),
          UserBubble(
            message: m,
            onExplain: () => _openExplain(m),
            onRetry: () async {
              // One request at a time: retrying while another reply is on its way would let the
              // two finish out of order (and unlock the composer while one is still sending).
              if (!_chat.canSend) return;
              _handleResult(await _chat.retry(m));
            },
            onDiscard: () => _chat.discard(m),
          ),
        ));
        // One sticker at a time: when Chatty's reply closes a milestone, its card celebrates instead.
        final milestoneNext = i + 1 < msgs.length && milestones.containsKey(msgs[i + 1].id);
        if (_chat.celebrate.contains(m.id) && !milestoneNext) {
          items.add((
            ValueKey('thumb-${m.id}'),
            const Padding(
              padding: EdgeInsets.only(left: 24),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Sticker('thumb_up', size: 110, semanticLabel: 'Chatty gives a thumbs up'),
              ),
            ),
          ));
        }
      } else {
        items.add((
          ValueKey('msg-$id'),
          TutorBubble(
            message: m,
            showTranslation: _translated.contains(m.id),
            onToggleTranslation: () =>
                setState(() => _translated.contains(m.id) ? _translated.remove(m.id) : _translated.add(m.id)),
            isPlaying: tts.isPlaying(m.id),
            playProgress: tts.isPlaying(m.id) ? tts.progress : 0,
            onPlay: () => tts.toggle(m.id, m.text, rate),
            onWordTap: (w) => _openWord(m, w),
            highlightedWord: _lookup?.messageId == m.id ? _lookup!.word : null,
          ),
        ));
        final milestone = milestones[m.id];
        if (milestone != null) {
          items.add((
            ValueKey('milestone-${m.id}'),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: MilestoneCard(
                title: _isFirstMilestone(m.id) ? context.s.milestoneFirst : context.s.milestoneNext,
                stats: context.s.milestoneStats(milestone.messages, milestone.fixes, milestone.minutes),
              ),
            ),
          ));
        }
      }
    }
    if (msgs.length == 1 && !msgs.first.isUser && msgs.first.quickReplies.isNotEmpty && !_chat.thinking) {
      items.add((
        const ValueKey('quick-replies'),
        QuickReplies(
          replies: msgs.first.quickReplies,
          onTap: (r) => _send(r, input: 'text'),
        ),
      ));
    }
    // While a new chat is being created, the same "hi" sticker waits above the dots
    // and stays in place (same key) when the greeting arrives.
    if (_chat.loading && _chat.isNew) items.add((const ValueKey('hi'), hiSticker));
    if (_chat.thinking || (_chat.loading && _chat.isNew)) {
      items.add((const ValueKey('thinking'), const ThinkingBubble()));
    }

    final reversed = items.reversed.toList();
    final indexOf = {for (var i = 0; i < reversed.length; i++) reversed[i].$1: i};
    return ListView.builder(
      controller: _scroll,
      reverse: true,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      itemCount: reversed.length,
      findChildIndexCallback: (key) => indexOf[key],
      itemBuilder: (_, i) => KeyedSubtree(
        key: reversed[i].$1,
        child: Padding(padding: const EdgeInsets.only(top: 10), child: reversed[i].$2),
      ),
    );
  }

  /// The very first milestone the learner reaches (in any conversation) is "First conversation — done!";
  /// later ones are "Great chat!". The id of the first one is remembered on the device.
  bool _isFirstMilestone(String tutorMessageId) {
    final prefs = ref.read(prefsProvider);
    final first = prefs.getString(firstMilestoneKey);
    if (first != null) return first == tutorMessageId;
    prefs.setString(firstMilestoneKey, tutorMessageId);
    return true;
  }

  Widget _separator(DateTime t) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final d = DateTime(t.year, t.month, t.day);
    final s = context.s;
    final label = d == today
        ? s.today
        : calendarDaysBetween(d, today) == 1
        ? s.yesterday
        : DateFormat.MMMEd(s.localeName).format(t);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: DateSeparator(label: label, time: DateFormat.jm(s.localeName).format(t)),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.topicId, required this.isFree, required this.avatarState, required this.onMenu});
  final String? topicId;
  final bool isFree;
  final AvatarState avatarState;
  final VoidCallback? onMenu;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = context.s;
    final subtitle = isFree ? s.freeTalk : topicLine(s, topicId);
    final status = switch (avatarState) {
      AvatarState.thinking => s.thinking,
      AvatarState.speaking => s.speaking,
      AvatarState.idle => null,
    };
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          decoration: BoxDecoration(
            color: c.bar,
            border: Border(bottom: BorderSide(color: c.sep, width: 0.5)),
          ),
          child: SafeArea(
            bottom: false,
            // At least 56 pt, taller with large Dynamic Type (a fixed 56 overflowed at 150 %).
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Row(
                children: [
                  Semantics(
                    button: true,
                    label: s.back,
                    child: GestureDetector(
                      onTap: () => Navigator.of(context).maybePop(),
                      child: SizedBox(
                        width: 44,
                        height: 44,
                        child: Icon(CupertinoIcons.chevron_back, color: c.accent, size: 26),
                      ),
                    ),
                  ),
                  ChattyAvatar(size: 40, state: avatarState),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Chatty', style: T.headline),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 200),
                          child: Text(
                            status ?? subtitle,
                            key: ValueKey(status ?? subtitle),
                            style: T.footnote.copyWith(color: status != null ? c.accent : c.text2),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (onMenu != null)
                    Semantics(
                      button: true,
                      label: s.conversationOptions,
                      child: GestureDetector(
                        onTap: onMenu,
                        child: Container(
                          width: 44,
                          height: 44,
                          margin: const EdgeInsets.only(right: 6),
                          alignment: Alignment.center,
                          child: Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(color: c.fill, shape: BoxShape.circle),
                            child: Icon(CupertinoIcons.ellipsis, size: 18, color: c.text),
                          ),
                        ),
                      ),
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

class _OfflineBanner extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(14), boxShadow: c.e2),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(color: c.fill, shape: BoxShape.circle),
            child: Icon(CupertinoIcons.wifi_slash, size: 16, color: c.text2),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: context.s.offlineTitle,
                    style: TextStyle(fontWeight: FontWeight.w600, color: c.text),
                  ),
                  TextSpan(text: context.s.offlineBody),
                ],
              ),
              style: T.subhead.copyWith(color: c.text2),
            ),
          ),
        ],
      ),
    );
  }
}

/// Text field + mic. While recording, the composer turns into a live transcript + recording bar.
class _Composer extends ConsumerStatefulWidget {
  const _Composer({
    super.key,
    required this.controller,
    required this.fromVoice,
    required this.canSend,
    required this.enabled,
    required this.hint,
    required this.onHint,
    required this.onSend,
    required this.onVoiceText,
  });

  final TextEditingController controller;
  final bool fromVoice;
  final bool canSend;
  final bool enabled;
  final Hint? hint;
  final ValueChanged<Hint> onHint;
  final VoidCallback onSend;
  final ValueChanged<String> onVoiceText;

  @override
  ConsumerState<_Composer> createState() => _ComposerState();
}

class _ComposerState extends ConsumerState<_Composer> with WidgetsBindingObserver {
  late final SpeechInput _input;
  late final VoiceRecorder _rec;
  final _focus = FocusNode();

  /// Microphone + speech recognition permission, re-checked whenever the app comes back to the
  /// foreground (the learner may have just changed it in Settings).
  MicAccess _access = MicAccess.notAsked;

  /// Access before the current recording started: tells "just refused the iOS prompt" from "refused earlier".
  MicAccess? _accessAtStart;

  bool get _micBlocked => _access == MicAccess.denied || _access == MicAccess.restricted;

  /// When Send was last tapped. The mic button takes Send's place as soon as the field clears,
  /// so the second tap of a double-tap on Send would otherwise start a recording.
  DateTime _sentAt = DateTime.fromMillisecondsSinceEpoch(0);

  bool get recording => _rec.isActive;

  void focus() => _focus.requestFocus();

  void _onSendTap() {
    _sentAt = DateTime.now();
    widget.onSend();
  }

  /// Toasts float above the composer: covering the mic would swallow the next tap on it.
  void _toast(String message) => showToast(context, message, above: context.size?.height ?? 0);

  @override
  void initState() {
    super.initState();
    _input = ref.read(speechInputProvider);
    _rec = VoiceRecorder(
      _input,
      onTranscript: (t) {
        HapticFeedback.lightImpact();
        widget.onVoiceText(t);
      },
      onFailure: _onVoiceFailure,
    )..addListener(_onChange);
    widget.controller.addListener(_onChange);
    WidgetsBinding.instance.addObserver(this);
    _refreshAccess();
  }

  void _onChange() => setState(() {});

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshAccess(announce: true);
    // Gone to the background mid-recording (not `inactive`: the iOS permission prompts cause that):
    // keep what was said so far, or drop a recording that hadn't started yet.
    if (state == AppLifecycleState.paused && _rec.isActive) {
      _rec.phase == RecordingPhase.listening ? _rec.done() : _rec.cancel();
    }
  }

  Future<void> _refreshAccess({bool announce = false}) async {
    final before = _access;
    final now = await _input.access();
    if (!mounted || now == _access) return;
    setState(() => _access = now);
    // Back from Settings with the mic turned on: say it's ready.
    if (announce && now == MicAccess.granted && (before == MicAccess.denied || before == MicAccess.restricted)) {
      _toast(context.s.micReady);
    }
  }

  Future<void> _onVoiceFailure(VoiceFailure f) async {
    if (!mounted) return;
    if (f != VoiceFailure.permission) {
      _toast(context.s.voiceFailure(f));
      return;
    }
    final asked = _accessAtStart == MicAccess.notAsked;
    final now = await _input.access();
    if (!mounted) return;
    setState(() => _access = now);
    if (asked && now != MicAccess.restricted) {
      // They just tapped "Don't Allow" in the iOS prompt: no lecture, the mic button now shows it's off.
      _toast(context.s.micDeclined);
    } else {
      await _explainMic();
    }
  }

  /// The mic is off: explain how to turn it on (or why it can't be), or let them type.
  Future<void> _explainMic() async {
    final access = _access == MicAccess.restricted ? MicAccess.restricted : MicAccess.denied;
    final typeInstead = await showMicAccessSheet(context, access: access, input: _input);
    if (typeInstead && mounted) _focus.requestFocus();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.controller.removeListener(_onChange);
    _rec.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    if (DateTime.now().difference(_sentAt) < const Duration(milliseconds: 700)) return;
    if (_micBlocked) {
      await _explainMic();
      return;
    }
    await ref.read(ttsProvider).stop();
    if (!mounted) return;
    FocusScope.of(context).unfocus();
    HapticFeedback.mediumImpact();
    _accessAtStart = _access;
    await _rec.start();
    if (_access == MicAccess.notAsked) _refreshAccess(); // the iOS prompts were just answered
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = context.s;
    final hasText = widget.controller.text.trim().isNotEmpty;
    final bottom = MediaQuery.of(context).padding.bottom;

    if (_rec.isActive) {
      final mm = _rec.seconds ~/ 60, ss = (_rec.seconds % 60).toString().padLeft(2, '0');
      final phase = _rec.phase;
      final status = switch (phase) {
        RecordingPhase.starting => s.micStarting,
        RecordingPhase.finishing => s.finishing,
        _ => s.listening,
      };
      return Padding(
        padding: EdgeInsets.fromLTRB(16, 6, 16, math.max(bottom, 12)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
              decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(R.card), boxShadow: c.e2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (phase == RecordingPhase.listening)
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(color: c.danger, shape: BoxShape.circle),
                        )
                      else
                        const CupertinoActivityIndicator(radius: 6),
                      const SizedBox(width: 6),
                      Text(
                        status,
                        style: T.footnote.copyWith(color: c.text2, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  // A minute of speech is many lines: cap the box and keep the newest words in view,
                  // so Done and ✕ stay on screen (on an iPhone SE they were pushed off it).
                  ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.22),
                    child: SingleChildScrollView(
                      reverse: true,
                      child: Text(
                        _rec.transcript.isEmpty
                            ? (phase == RecordingPhase.listening ? s.startSpeaking : ' ')
                            : _rec.transcript,
                        style: T.body.copyWith(color: _rec.transcript.isEmpty ? c.text3 : c.text),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Container(
              height: 56,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(28), boxShadow: c.e2),
              child: Row(
                children: [
                  Semantics(
                    button: true,
                    label: s.cancelRecording,
                    child: GestureDetector(
                      onTap: _rec.cancel,
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(color: c.fill, shape: BoxShape.circle),
                        child: Icon(CupertinoIcons.xmark, size: 18, color: c.text2),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text('$mm:$ss', style: T.headline.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _Waveform(levels: _rec.levels, color: c.accent),
                  ),
                  const SizedBox(width: 12),
                  Semantics(
                    button: true,
                    label: s.done,
                    child: GestureDetector(
                      onTap: phase == RecordingPhase.listening ? _rec.done : null,
                      child: AnimatedOpacity(
                        duration: const Duration(milliseconds: 150),
                        opacity: phase == RecordingPhase.starting ? 0.5 : 1,
                        child: Container(
                          height: 44,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          decoration: BoxDecoration(
                            gradient: ChattyColors.gradient,
                            borderRadius: BorderRadius.circular(22),
                            boxShadow: c.glow,
                          ),
                          child: Row(
                            children: [
                              phase == RecordingPhase.finishing
                                  ? const CupertinoActivityIndicator(color: Colors.white, radius: 8)
                                  : const Icon(CupertinoIcons.checkmark_alt, size: 18, color: Colors.white),
                              const SizedBox(width: 6),
                              Text(s.done, style: T.headline.copyWith(color: Colors.white)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              s.voiceGoesToField,
              style: T.footnote.copyWith(color: c.text3),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    return Container(
      color: c.bg,
      padding: EdgeInsets.fromLTRB(16, 0, 16, math.max(bottom, 10) + 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            child: widget.hint != null && !hasText
                ? Align(
                    alignment: Alignment.centerRight,
                    child: Pill(
                      label: s.whatToSay,
                      icon: CupertinoIcons.lightbulb,
                      tone: PillTone.hint,
                      onTap: () => widget.onHint(widget.hint!),
                    ),
                  )
                : const SizedBox(width: double.infinity, height: 6),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  constraints: const BoxConstraints(minHeight: 48),
                  padding: const EdgeInsets.fromLTRB(16, 4, 12, 4),
                  decoration: BoxDecoration(
                    color: c.surface,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: widget.fromVoice ? c.accent : c.sep, width: widget.fromVoice ? 1.5 : 1),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (widget.fromVoice)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text.rich(
                            TextSpan(
                              children: [
                                WidgetSpan(
                                  alignment: PlaceholderAlignment.middle,
                                  child: Padding(
                                    padding: const EdgeInsets.only(right: 4),
                                    child: Icon(CupertinoIcons.mic, size: 12, color: c.accent),
                                  ),
                                ),
                                TextSpan(
                                  text: s.fromYourVoice,
                                  style: TextStyle(color: c.accent),
                                ),
                                TextSpan(
                                  text: s.editIfNeeded,
                                  style: TextStyle(color: c.text3, fontWeight: FontWeight.w400),
                                ),
                              ],
                            ),
                            style: T.caption,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      TextField(
                        controller: widget.controller,
                        focusNode: _focus,
                        enabled: widget.enabled,
                        minLines: 1,
                        maxLines: 5,
                        maxLength: maxMessageLength,
                        textCapitalization: TextCapitalization.sentences,
                        style: T.body.copyWith(height: 22 / 17),
                        decoration: InputDecoration(
                          isDense: true,
                          border: InputBorder.none,
                          counterText: '',
                          hintText: s.replyPlaceholder,
                          hintMaxLines: 1, // a placeholder split over two lines looks like typed text
                          hintStyle: T.body.copyWith(color: c.text3),
                          contentPadding: const EdgeInsets.symmetric(vertical: 9),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              if (hasText)
                Semantics(
                  button: true,
                  label: s.send,
                  child: GestureDetector(
                    onTap: widget.canSend ? _onSendTap : null,
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 150),
                      opacity: widget.canSend ? 1 : 0.45,
                      child: Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          gradient: ChattyColors.gradient,
                          shape: BoxShape.circle,
                          boxShadow: widget.canSend ? c.glow : null,
                        ),
                        child: const Icon(CupertinoIcons.arrow_up, color: Colors.white, size: 22),
                      ),
                    ),
                  ),
                )
              else
                Semantics(
                  button: true,
                  label: _micBlocked ? s.micOff : s.recordVoice,
                  child: GestureDetector(
                    onTap: widget.enabled ? _start : null,
                    // Off: a quiet grey button with a crossed-out mic, so it's clear before tapping.
                    child: Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        gradient: _micBlocked ? null : ChattyColors.gradient,
                        color: _micBlocked ? c.fill2 : null,
                        shape: BoxShape.circle,
                        boxShadow: _micBlocked ? null : c.glow,
                      ),
                      child: Icon(
                        _micBlocked ? CupertinoIcons.mic_slash_fill : CupertinoIcons.mic_fill,
                        color: _micBlocked ? c.text2 : Colors.white,
                        size: 26,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Waveform extends StatelessWidget {
  const _Waveform({required this.levels, required this.color});
  final List<double> levels;
  final Color color;

  @override
  Widget build(BuildContext context) {
    // Show as many of the most recent levels as fit (a bar + gap = 6pt).
    return LayoutBuilder(
      builder: (context, box) {
        final count = (box.maxWidth / 6).floor().clamp(0, levels.length);
        final shown = levels.sublist(levels.length - count);
        return SizedBox(
          height: 28,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final l in shown)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 100),
                  width: 3,
                  height: 4 + 24 * l,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.35 + 0.65 * l),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
