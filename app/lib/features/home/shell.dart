import 'dart:ui';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/theme.dart';
import '../chat/chat_screen.dart';
import '../settings/settings_screen.dart';
import '../words/words_screen.dart';
import 'home_screen.dart';

/// Opens a chat and refreshes the lists that depend on it when the user comes back.
Future<void> openChat(BuildContext context, WidgetRef ref, {String? conversationId, String? topicId}) async {
  await Navigator.of(context).push(
    CupertinoPageRoute(
      builder: (_) => ChatScreen(conversationId: conversationId, topicId: topicId),
    ),
  );
  ref.invalidate(conversationsProvider);
  ref.invalidate(statsProvider);
}

class MainShell extends ConsumerStatefulWidget {
  const MainShell({super.key, required this.user});
  final User user;

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell> with WidgetsBindingObserver {
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Right after onboarding, jump straight into the first conversation.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final topic = ref.read(pendingChatProvider);
      if (topic != null && mounted) {
        ref.read(pendingChatProvider.notifier).set(null);
        openChat(context, ref, topicId: topic);
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Back from the background (maybe the next morning): the date, streak and "words today"
  /// on Home would otherwise stay as they were.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.invalidate(statsProvider);
      ref.invalidate(conversationsProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Scaffold(
      body: IndexedStack(
        index: _tab,
        children: [
          HomeScreen(user: widget.user),
          const WordsScreen(),
          SettingsScreen(user: widget.user),
        ],
      ),
      extendBody: true,
      bottomNavigationBar: ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: Container(
            decoration: BoxDecoration(
              color: c.bar,
              border: Border(top: BorderSide(color: c.sep, width: 0.5)),
            ),
            child: SafeArea(
              top: false,
              child: SizedBox(
                height: 54,
                child: Row(
                  children: [
                    _TabItem(
                      label: context.s.tabHome,
                      icon: CupertinoIcons.house,
                      activeIcon: CupertinoIcons.house_fill,
                      index: 0,
                      current: _tab,
                      onTap: _select,
                    ),
                    _TabItem(
                      label: context.s.tabWords,
                      icon: CupertinoIcons.bookmark,
                      activeIcon: CupertinoIcons.bookmark_fill,
                      index: 1,
                      current: _tab,
                      onTap: _select,
                    ),
                    _TabItem(
                      label: context.s.tabSettings,
                      icon: CupertinoIcons.gear,
                      activeIcon: CupertinoIcons.gear_solid,
                      index: 2,
                      current: _tab,
                      onTap: _select,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _select(int i) {
    if (i == _tab) return;
    HapticFeedback.selectionClick();
    if (i == 1) ref.invalidate(wordsProvider);
    if (i == 0) {
      ref.invalidate(conversationsProvider);
      ref.invalidate(statsProvider);
    }
    setState(() => _tab = i);
  }
}

class _TabItem extends StatelessWidget {
  const _TabItem({
    required this.label,
    required this.icon,
    required this.activeIcon,
    required this.index,
    required this.current,
    required this.onTap,
  });

  final String label;
  final IconData icon, activeIcon;
  final int index, current;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final active = index == current;
    return Expanded(
      child: Semantics(
        selected: active,
        button: true,
        label: label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onTap(index),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(active ? activeIcon : icon, size: 24, color: active ? c.accent : c.text3),
              const SizedBox(height: 2),
              Text(
                label,
                style: T.caption.copyWith(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: active ? c.accent : c.text3,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
