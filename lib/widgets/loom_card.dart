import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:loom/models/loom.dart';
import 'package:loom/providers/clock.dart';
import 'package:loom/providers/looms_notifier.dart';
import 'package:loom/providers/ticker.dart';
import 'package:loom/utils/duration_format.dart';
import 'package:loom/widgets/loom_name_dialog.dart';

enum _LoomAction { rename, reset, delete }

/// One loom: its name, elapsed time, a play/pause button and a ⋯ menu.
class LoomCard extends ConsumerWidget {
  const LoomCard({super.key, required this.loom});

  final Loom loom;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Only a running card listens to the ticker, so paused cards never
    // rebuild and the ticker stops when nothing is running.
    final elapsed = loom.isRunning
        ? loom.elapsedAt(
            ref.watch(tickerProvider).value ?? ref.watch(clockProvider)(),
          )
        : loom.accumulated;

    final colors = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final notifier = ref.read(loomsProvider.notifier);

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: loom.isRunning ? colors.primary : Colors.transparent,
          width: 1.5,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    loom.name,
                    style: textTheme.titleMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    formatElapsed(elapsed),
                    style: textTheme.headlineMedium?.copyWith(
                      fontFamily: 'JetBrains Mono',
                      // Fixed-width digits, so the time doesn't jiggle.
                      fontFeatures: const [FontFeature.tabularFigures()],
                      color: loom.isRunning ? colors.primary : null,
                    ),
                  ),
                ],
              ),
            ),
            IconButton.filledTonal(
              tooltip: loom.isRunning ? 'Pause' : 'Start',
              onPressed: () => loom.isRunning
                  ? notifier.pause(loom.id)
                  : notifier.start(loom.id),
              icon: Icon(loom.isRunning ? Icons.pause : Icons.play_arrow),
            ),
            PopupMenuButton<_LoomAction>(
              tooltip: 'More',
              onSelected: (action) => _onAction(context, notifier, action),
              itemBuilder: (context) => const [
                PopupMenuItem(value: _LoomAction.rename, child: Text('Rename')),
                PopupMenuItem(value: _LoomAction.reset, child: Text('Reset')),
                PopupMenuItem(value: _LoomAction.delete, child: Text('Delete')),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _onAction(
    BuildContext context,
    LoomsNotifier notifier,
    _LoomAction action,
  ) =>
      switch (action) {
        _LoomAction.rename => _rename(context, notifier),
        _LoomAction.reset => _reset(context, notifier),
        _LoomAction.delete => _delete(context, notifier),
      };

  Future<void> _rename(BuildContext context, LoomsNotifier notifier) async {
    final name = await showLoomNameDialog(context, initialName: loom.name);
    if (name != null) await notifier.rename(loom.id, name);
  }

  Future<void> _reset(BuildContext context, LoomsNotifier notifier) async {
    final confirmed = await _confirm(
      context,
      title: "Reset '${loom.name}' to 0:00:00?",
      action: 'Reset',
    );
    if (confirmed) await notifier.reset(loom.id);
  }

  Future<void> _delete(BuildContext context, LoomsNotifier notifier) async {
    final confirmed = await _confirm(
      context,
      title: "Delete '${loom.name}'?",
      message: 'Its tracked time will be lost.',
      action: 'Delete',
    );
    if (confirmed) await notifier.delete(loom.id);
  }
}

Future<bool> _confirm(
  BuildContext context, {
  required String title,
  String? message,
  required String action,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: message == null ? null : Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(action),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}
