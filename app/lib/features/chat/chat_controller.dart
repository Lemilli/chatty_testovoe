import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../core/api.dart';
import '../../core/models.dart';

/// A summary card Chatty shows after a stretch of conversation (design: ChatLong).
class Milestone {
  const Milestone({required this.messages, required this.fixes, required this.minutes});
  final int messages, fixes, minutes;
}

/// Milestones are reached when Chatty answers the learner's 5th message, then every 10th (15, 25…).
bool isMilestoneCount(int userMessages) => userMessages >= 5 && (userMessages - 5) % 10 == 0;

/// The milestones in a thread, keyed by the id of Chatty's reply that closes each one.
/// Pure and deterministic, so reopening a conversation shows the same cards in the same places.
/// Time is "active" time: gaps between messages count up to 5 minutes each, so a chat that
/// spans two days doesn't claim 1,440 minutes of practice.
Map<String, Milestone> computeMilestones(List<Message> messages) {
  final result = <String, Milestone>{};
  var users = 0, fixes = 0, count = 0;
  var active = Duration.zero;
  var due = false;
  DateTime? prev;
  for (final m in messages) {
    if (m.status != SendStatus.sent) continue;
    count++;
    if (prev != null) {
      final gap = m.createdAt.difference(prev);
      active += gap.isNegative ? Duration.zero : (gap > const Duration(minutes: 5) ? const Duration(minutes: 5) : gap);
    }
    prev = m.createdAt;
    if (m.isUser) {
      users++;
      final c = m.correction;
      if (c != null && c.type == CorrectionType.fixed) fixes += c.edits.isEmpty ? 1 : c.edits.length;
      due = isMilestoneCount(users);
    } else if (due) {
      due = false;
      final minutes = (active.inSeconds / 60).round();
      result[m.id] = Milestone(messages: count, fixes: fixes, minutes: minutes < 1 ? 1 : minutes);
    }
  }
  return result;
}

/// State of one conversation: loading/creating it, sending messages with optimistic
/// "sending" bubbles, retrying failed sends (same client_id → idempotent on the server).
class ChatController extends ChangeNotifier {
  ChatController(this._api, {String? conversationId, this.topicId})
    : _conversationId = conversationId; // ignore: prefer_initializing_formals

  final ChattyApi _api;
  final String? topicId;
  String? _conversationId;

  Conversation? conversation;
  List<Message> messages = const [];
  bool loading = true;
  ApiException? loadError;
  bool thinking = false;

  /// The last send failed because the network was down (shows the offline banner).
  bool offline = false;

  /// Ids of user messages that were mistake-free in this session (Chatty reacts with a sticker).
  final Set<String> celebrate = {};

  bool _disposed = false;

  bool get isNew => _conversationId == null;
  bool get canSend => !loading && !thinking && conversation != null;

  Message? get lastTutor {
    for (var i = messages.length - 1; i >= 0; i--) {
      if (!messages[i].isUser) return messages[i];
    }
    return null;
  }

  /// Loads the thread, or creates a new conversation where Chatty speaks first.
  /// Returns Chatty's opening message when a conversation was just created.
  Future<Message?> load() async {
    final creating = _conversationId == null;
    loading = true;
    loadError = null;
    _notify();
    try {
      final r = creating ? await _api.createConversation(topicId) : await _api.getConversation(_conversationId!);
      conversation = r.conversation;
      _conversationId = r.conversation.id;
      messages = r.messages;
      loading = false;
      _notify();
      return creating ? lastTutor : null;
    } on ApiException catch (e) {
      loading = false;
      loadError = e;
      _notify();
      return null;
    }
  }

  /// Sends a message. Returns Chatty's reply, or null if the send failed (the bubble shows Retry).
  Future<({Message? reply, ApiException? error})> send(String text, {required String input}) {
    final clientId = const Uuid().v4();
    messages = [...messages, Message.pending(clientId: clientId, text: text, input: input)];
    return _deliver(clientId);
  }

  Future<({Message? reply, ApiException? error})> retry(Message failed) => _deliver(failed.clientId!);

  void discard(Message failed) {
    messages = messages.where((m) => m.clientId != failed.clientId || m.status == SendStatus.sent).toList();
    if (!messages.any((m) => m.status == SendStatus.failed)) offline = false;
    _notify();
  }

  Future<({Message? reply, ApiException? error})> _deliver(String clientId) async {
    final i = messages.indexWhere((m) => m.clientId == clientId && m.status != SendStatus.sent);
    if (i < 0 || conversation == null) return (reply: null, error: null);
    final pending = messages[i].withStatus(SendStatus.sending);
    messages = [...messages]..[i] = pending;
    thinking = true;
    _notify();
    try {
      final r = await _api.sendMessage(conversation!.id, text: pending.text, clientId: clientId, input: pending.input);
      final j = messages.indexWhere((m) => m.clientId == clientId && m.status != SendStatus.sent);
      final next = [...messages];
      if (j >= 0) next.removeAt(j);
      // Keep the pair at the end of the thread, in order.
      next.add(r.user);
      next.add(r.tutor);
      messages = next;
      if (r.user.correction?.isPerfect ?? false) celebrate.add(r.user.id);
      thinking = false;
      offline = messages.any((m) => m.status == SendStatus.failed) && offline;
      _notify();
      return (reply: r.tutor, error: null);
    } on ApiException catch (e) {
      final j = messages.indexWhere((m) => m.clientId == clientId && m.status != SendStatus.sent);
      if (j >= 0) messages = [...messages]..[j] = messages[j].withStatus(SendStatus.failed);
      thinking = false;
      offline = e.isOffline;
      _notify();
      return (reply: null, error: e);
    }
  }

  /// Asks a follow-up question about a corrected message and keeps the answer on that message,
  /// so Explain shows the history when it is opened again. Throws [ApiException].
  Future<FollowUp> askFollowUp(String messageId, String question) async {
    final answer = await _api.askFollowUp(messageId, question);
    final i = messages.indexWhere((m) => m.id == messageId);
    if (i >= 0) {
      messages = [...messages]..[i] = messages[i].copyWith(followUps: [...messages[i].followUps, answer]);
      _notify();
    }
    return answer;
  }

  Future<void> deleteConversation() async {
    if (conversation != null) await _api.deleteConversation(conversation!.id);
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
