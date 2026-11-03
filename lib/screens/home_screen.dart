import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:loom/models/loom.dart';
import 'package:loom/providers/looms_notifier.dart';
import 'package:loom/providers/storage_notice.dart';
import 'package:loom/providers/ticker.dart';
import 'package:loom/widgets/loom_card.dart';
import 'package:loom/widgets/loom_name_dialog.dart';

/// The user-facing text for a [StorageNotice].
String storageNoticeMessage(StorageNotice notice) => switch (notice) {
      StorageNotice.recoveredFromUnreadableData =>
        "Saved data couldn't be read. A backup was kept and Loom started fresh.",
      StorageNotice.saveFailed =>
        "Couldn't save — changes may be lost if the app closes.",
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
      onResume: () => ref.invalidate(tickerProvider),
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

  @override
  Widget build(BuildContext context) {
    ref.listen<StorageNotice?>(storageNoticeProvider, (previous, next) {
      if (next == null) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(storageNoticeMessage(next))),
      );
      ref.read(storageNoticeProvider.notifier).clear();
    });

    final looms = ref.watch(loomsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Loom'),
        elevation: 0,
        backgroundColor: Colors.transparent,
        titleTextStyle: const TextStyle(
          letterSpacing: 4,
          fontSize: 30,
          color: Colors.blue,
          fontFamily: 'JetBrains Mono',
        ),
        animateColor: true,
        actionsIconTheme: const IconThemeData(color: Colors.blue),
        actions: [
          IconButton(
            tooltip: 'New loom',
            onPressed: looms.hasValue ? _addLoom : null,
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      body: looms.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => _LoadError(
          onRetry: () => ref.invalidate(loomsProvider),
        ),
        data: (items) =>
            items.isEmpty ? const _EmptyState() : _LoomList(looms: items),
      ),
    );
  }
}

class _LoomList extends StatelessWidget {
  const _LoomList({required this.looms});

  final List<Loom> looms;

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
      itemCount: looms.length,
      itemBuilder: (context, index) {
        final loom = looms[index];
        return LoomCard(key: ValueKey(loom.id), loom: loom);
      },
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Text('No looms yet. Tap + to start one.', textAlign: TextAlign.center),
      ),
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text("Couldn't load your looms"),
          const SizedBox(height: 12),
          FilledButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}
