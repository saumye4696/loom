import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:loom/models/loom.dart';
import 'package:loom/providers/clock.dart';
import 'package:loom/providers/looms_notifier.dart';
import 'package:loom/utils/duration_format.dart';
import 'package:loom/widgets/dialog_constraints.dart';
import 'package:loom/widgets/loom_name_dialog.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

enum _LoomAction { rename, reset, delete }

/// Opens the ⋯ bottom sheet for [loom] and carries out the chosen action,
/// asking for confirmation before Reset and Delete.
Future<void> showLoomActions(
  BuildContext context,
  WidgetRef ref,
  Loom loom,
) async {
  final action = await showShadSheet<_LoomAction>(
    context: context,
    side: ShadSheetSide.bottom,
    builder: (context) => _LoomActionsSheet(loom: loom),
  );
  if (action == null || !context.mounted) return;

  final notifier = ref.read(loomsProvider.notifier);
  switch (action) {
    case _LoomAction.rename:
      final name = await showLoomNameDialog(context, initialName: loom.name);
      if (name != null) await notifier.rename(loom.id, name);
    case _LoomAction.reset:
      final confirmed = await _confirm(
        context,
        title: "Reset '${loom.name}'?",
        description: 'The timer stops and goes back to 0:00:00.',
        action: 'Reset',
        destructive: false,
      );
      if (confirmed) await notifier.reset(loom.id);
    case _LoomAction.delete:
      // State the time as it is now, not when the card was last drawn.
      final current = ref
              .read(loomsProvider)
              .value
              ?.where((l) => l.id == loom.id)
              .firstOrNull ??
          loom;
      final time = formatElapsed(current.elapsedAt(ref.read(clockProvider)()));
      if (!context.mounted) return;
      final confirmed = await _confirm(
        context,
        title: "Delete '${loom.name}'?",
        description: "Its tracked time ($time) will be lost. This can't be undone.",
        action: 'Delete',
        destructive: true,
      );
      if (confirmed) await notifier.delete(loom.id);
  }
}

class _LoomActionsSheet extends StatelessWidget {
  const _LoomActionsSheet({required this.loom});

  final Loom loom;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return ShadSheet(
      title: Text(loom.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      description: Text(
        loom.isRunning
            ? 'Running'
            : 'Paused at ${formatElapsed(loom.accumulated)}',
      ),
      child: Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Container(
          decoration: BoxDecoration(
            border: Border.all(color: theme.colorScheme.border),
            borderRadius: BorderRadius.circular(8),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _SheetRow(
                icon: LucideIcons.pencil,
                label: 'Rename',
                action: _LoomAction.rename,
              ),
              Divider(height: 1, thickness: 1, color: theme.colorScheme.border),
              const _SheetRow(
                icon: LucideIcons.rotateCcw,
                label: 'Reset to 0:00:00',
                action: _LoomAction.reset,
              ),
              Container(
                height: 6,
                decoration: BoxDecoration(
                  color: theme.colorScheme.muted,
                  border: Border.symmetric(
                    horizontal: BorderSide(color: theme.colorScheme.border),
                  ),
                ),
              ),
              const _SheetRow(
                icon: LucideIcons.trash2,
                label: 'Delete',
                action: _LoomAction.delete,
                destructive: true,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SheetRow extends StatelessWidget {
  const _SheetRow({
    required this.icon,
    required this.label,
    required this.action,
    this.destructive = false,
  });

  final IconData icon;
  final String label;
  final _LoomAction action;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final colors = ShadTheme.of(context).colorScheme;
    final color = destructive ? colors.destructive : colors.foreground;
    return ShadButton.ghost(
      height: 52,
      width: double.infinity,
      mainAxisAlignment: MainAxisAlignment.start,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      gap: 12,
      foregroundColor: color,
      hoverForegroundColor: color,
      leading: Icon(
        icon,
        size: 18,
        color: destructive ? colors.destructive : colors.mutedForeground,
      ),
      onPressed: () => Navigator.of(context).pop(action),
      child: Text(label, style: const TextStyle(fontSize: 15)),
    );
  }
}

Future<bool> _confirm(
  BuildContext context, {
  required String title,
  required String description,
  required String action,
  required bool destructive,
}) async {
  final confirmed = await showShadDialog<bool>(
    context: context,
    builder: (context) => ShadDialog.alert(
      constraints: dialogConstraints(context),
      title: Text(title),
      description: Text(description),
      actionsAxis: Axis.vertical,
      actions: [
        if (destructive)
          ShadButton.destructive(
            width: double.infinity,
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(action),
          )
        else
          ShadButton(
            width: double.infinity,
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(action),
          ),
        ShadButton.outline(
          width: double.infinity,
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}
