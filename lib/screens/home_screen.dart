import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:loom/models/loom.dart';
import 'package:loom/providers/live_activity_sync.dart';
import 'package:loom/providers/looms_notifier.dart';
import 'package:loom/providers/storage_notice.dart';
import 'package:loom/providers/ticker.dart';
import 'package:loom/utils/loom_summary.dart';
import 'package:loom/widgets/loom_actions_sheet.dart';
import 'package:loom/widgets/loom_card.dart';
import 'package:loom/widgets/loom_name_dialog.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

/// Toast title for a [StorageNotice].
String storageNoticeTitle(StorageNotice notice) => switch (notice) {
      StorageNotice.recoveredFromUnreadableData =>
        "Saved data couldn't be read",
      StorageNotice.saveFailed => "Couldn't save",
    };

/// Toast description for a [StorageNotice].
String storageNoticeDescription(StorageNotice notice) => switch (notice) {
      StorageNotice.recoveredFromUnreadableData =>
        'A backup was kept and Loom started fresh.',
      StorageNotice.saveFailed => 'Changes may be lost if the app closes.',
    };

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Timers are already correct after a trip to the background (they are
    // timestamps), but restarting the ticker repaints them immediately
    // instead of up to a second later.
    _lifecycle = AppLifecycleListener(
      onResume: () {
        ref.invalidate(tickerProvider);
        // A loom may have been paused from the Lock Screen while away.
        unawaited(ref.read(loomsProvider.notifier).reload());
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _addLoom() async {
    final name = await showLoomNameDialog(context);
    if (name == null || !mounted) return;
    await ref.read(loomsProvider.notifier).add(name);
  }

  void _showNotice(StorageNotice notice) {
    final title = Text(storageNoticeTitle(notice));
    final description = Text(storageNoticeDescription(notice));
    ShadToaster.of(context).show(
      notice == StorageNotice.saveFailed
          ? ShadToast.destructive(title: title, description: description)
          : ShadToast(title: title, description: description),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(liveActivitySyncProvider);
    ref.listen<StorageNotice?>(storageNoticeProvider, (previous, next) {
      if (next == null) return;
      _showNotice(next);
      ref.read(storageNoticeProvider.notifier).clear();
    });

    final looms = ref.watch(loomsProvider);
    final loaded = looms.value;

    return Scaffold(
      backgroundColor: ShadTheme.of(context).colorScheme.background,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Header(
              summary: loaded == null ? '' : loomSummary(loaded),
              onNew: loaded == null ? null : _addLoom,
            ),
            Expanded(
              child: looms.when(
                // shadcn has no spinner; a short indeterminate bar is its
                // loading indicator.
                loading: () => const Center(
                  child: SizedBox(
                    width: 120,
                    child: ShadProgress(
                      minHeight: 4,
                      semanticsLabel: 'Loading looms',
                    ),
                  ),
                ),
                error: (error, stackTrace) => _Message(
                  icon: LucideIcons.cloudOff,
                  title: "Couldn't load your looms",
                  description: 'Something went wrong reading your saved looms.',
                  action: ShadButton.outline(
                    leading: const Icon(LucideIcons.refreshCw, size: 16),
                    onPressed: () => ref.invalidate(loomsProvider),
                    child: const Text('Retry'),
                  ),
                ),
                data: (items) => items.isEmpty
                    ? _Message(
                        icon: LucideIcons.timer,
                        title: 'No looms yet',
                        description:
                            'Create a loom for each task you want to time. '
                            'They keep counting even when Loom is closed.',
                        action: ShadButton(
                          leading: const Icon(LucideIcons.plus, size: 16),
                          onPressed: _addLoom,
                          child: const Text('New loom'),
                        ),
                      )
                    : _LoomList(
                        looms: items,
                        onMore: (loom) => showLoomActions(context, ref, loom),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.summary, required this.onNew});

  final String summary;
  final VoidCallback? onNew;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Loom',
                  style: theme.textTheme.h3.copyWith(
                    fontSize: 28,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.8,
                    height: 1.1,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  summary,
                  style: theme.textTheme.muted.copyWith(
                    color: theme.colorScheme.mutedForeground,
                  ),
                ),
              ],
            ),
          ),
          ShadButton(
            size: ShadButtonSize.sm,
            leading: const Icon(LucideIcons.plus, size: 16),
            enabled: onNew != null,
            onPressed: onNew,
            child: const Text('New loom'),
          ),
        ],
      ),
    );
  }
}

class _LoomList extends StatelessWidget {
  const _LoomList({required this.looms, required this.onMore});

  final List<Loom> looms;
  final void Function(Loom loom) onMore;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
      itemCount: looms.length,
      separatorBuilder: (context, index) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final loom = looms[index];
        return LoomCard(
          key: ValueKey(loom.id),
          loom: loom,
          onMore: () => onMore(loom),
        );
      },
    );
  }
}

/// Centered icon, title, description and one action: the empty state and
/// the load-error state.
class _Message extends StatelessWidget {
  const _Message({
    required this.icon,
    required this.title,
    required this.description,
    required this.action,
  });

  final IconData icon;
  final String title;
  final String description;
  final Widget action;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(40, 0, 40, 96),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: theme.colorScheme.muted,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, size: 26, color: theme.colorScheme.foreground),
            ),
            const SizedBox(height: 18),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.h4.copyWith(fontSize: 20),
            ),
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 290),
              child: Text(
                description,
                textAlign: TextAlign.center,
                style: theme.textTheme.muted.copyWith(
                  fontSize: 15,
                  height: 1.5,
                  color: theme.colorScheme.mutedForeground,
                ),
              ),
            ),
            const SizedBox(height: 22),
            action,
          ],
        ),
      ),
    );
  }
}
