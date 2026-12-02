import 'dart:convert';

import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'models.dart';

/// Overridden in main() once SharedPreferences, the device id and the timezone are known.
final prefsProvider = Provider<SharedPreferences>((ref) => throw UnimplementedError());

/// Prefs key: id of Chatty's message that closed the learner's first conversation milestone.
const firstMilestoneKey = 'first_milestone';
final sessionProvider = Provider<({String deviceId, String timezone})>((ref) => throw UnimplementedError());

final apiProvider = Provider<ChattyApi>((ref) {
  final s = ref.watch(sessionProvider);
  return ChattyApi(deviceId: s.deviceId, timezone: s.timezone);
});

/// The learner's profile. `null` = onboarding not finished.
/// The last known profile is cached on device so the app opens instantly and offline.
class ProfileNotifier extends AsyncNotifier<User?> {
  static const _key = 'profile_v1';

  SharedPreferences get _prefs => ref.read(prefsProvider);
  ChattyApi get _api => ref.read(apiProvider);

  /// Bumped by every local change, so a slower background refresh doesn't overwrite it.
  int _version = 0;

  @override
  Future<User?> build() async {
    final cached = _prefs.getString(_key);
    if (cached != null) {
      User? user;
      try {
        user = User.fromJson(jsonDecode(cached) as Map<String, dynamic>);
      } catch (_) {
        // An unreadable cache (e.g. from an older app version) must not lock the app:
        // drop it and ask the server instead.
        await _prefs.remove(_key);
        final fresh = await _api.getMe();
        if (fresh != null) _cache(fresh);
        return fresh;
      }
      Future.microtask(_refreshQuietly);
      return user;
    }
    // A successful onboarding always caches the profile, so without a cache this device id
    // is unknown to the server: go straight to onboarding without a network round trip.
    return null;
  }

  Future<void> _refreshQuietly() async {
    final version = _version;
    try {
      final fresh = await _api.getMe();
      if (!ref.mounted || version != _version) return;
      if (fresh == null) {
        // The server forgot this device (e.g. database wiped): start over cleanly.
        await _prefs.remove(_key);
        state = const AsyncData(null);
      } else {
        _cache(fresh);
        state = AsyncData(fresh);
      }
    } catch (_) {
      // Offline: keep the cached profile.
    }
  }

  void _cache(User u) => _prefs.setString(_key, jsonEncode(u.toJson()));

  /// First save at the end of onboarding.
  Future<void> create(User user) async {
    _version++;
    final saved = await _api.putMe(user.toJson());
    _cache(saved);
    state = AsyncData(saved);
  }

  /// Optimistic partial update from Settings; reverts if the server rejects it.
  Future<void> patch(User updated, Map<String, dynamic> body) async {
    final previous = state.value;
    final version = ++_version;
    state = AsyncData(updated);
    try {
      final saved = await _api.putMe(body);
      // A later change is already on its way: its own response will be the final word.
      if (version != _version) return;
      _cache(saved);
      if (ref.mounted) state = AsyncData(saved);
    } catch (e) {
      // Undo only if nothing was changed since (undoing would also wipe that later change).
      if (ref.mounted && version == _version) state = AsyncData(previous);
      rethrow;
    }
  }

  Future<void> retry() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(build);
  }
}

final profileProvider = AsyncNotifierProvider<ProfileNotifier, User?>(ProfileNotifier.new);

final statsProvider = FutureProvider<Stats>((ref) => ref.watch(apiProvider).getStats());

class ConversationsNotifier extends AsyncNotifier<List<Conversation>> {
  @override
  Future<List<Conversation>> build() => ref.watch(apiProvider).getConversations();

  /// Removes it from the list at once (a swiped-away card must not stay in the tree),
  /// and puts it back if the server refuses.
  Future<void> remove(String id) async {
    final before = state.value ?? const [];
    state = AsyncData(before.where((c) => c.id != id).toList());
    try {
      await ref.read(apiProvider).deleteConversation(id);
    } catch (e) {
      // Let one frame drop the swiped-away card first: putting it back in the same frame would
      // keep the dismissed Dismissible in the tree.
      await SchedulerBinding.instance.endOfFrame;
      if (ref.mounted) state = AsyncData(before);
      rethrow;
    }
  }
}

final conversationsProvider = AsyncNotifierProvider<ConversationsNotifier, List<Conversation>>(
  ConversationsNotifier.new,
);

class WordsNotifier extends AsyncNotifier<List<SavedWord>> {
  @override
  Future<List<SavedWord>> build() => ref.read(apiProvider).getWords();

  Future<void> remove(SavedWord w) async {
    final before = state.value ?? const [];
    state = AsyncData(before.where((x) => x.id != w.id).toList());
    try {
      await ref.read(apiProvider).deleteWord(w.id);
    } catch (e) {
      if (ref.mounted) state = AsyncData(before);
      rethrow;
    }
  }

  void added(SavedWord w) {
    final before = state.value;
    if (before != null) state = AsyncData([w, ...before]);
  }
}

final wordsProvider = AsyncNotifierProvider<WordsNotifier, List<SavedWord>>(WordsNotifier.new);

/// Topic of the first conversation to open right after onboarding.
class PendingChat extends Notifier<String?> {
  @override
  String? build() => null;
  void set(String? topicId) => state = topicId;
}

final pendingChatProvider = NotifierProvider<PendingChat, String?>(PendingChat.new);
