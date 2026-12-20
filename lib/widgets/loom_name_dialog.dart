import 'package:flutter/material.dart';
import 'package:loom/models/loom.dart';
import 'package:loom/widgets/dialog_constraints.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

/// Asks for a loom name. Pass [initialName] to rename an existing loom.
///
/// Returns the trimmed name, or `null` if the user cancelled.
Future<String?> showLoomNameDialog(BuildContext context, {String? initialName}) {
  return showShadDialog<String>(
    context: context,
    builder: (context) => LoomNameDialog(initialName: initialName),
  );
}

class LoomNameDialog extends StatefulWidget {
  const LoomNameDialog({super.key, this.initialName});

  final String? initialName;

  @override
  State<LoomNameDialog> createState() => _LoomNameDialogState();
}

class _LoomNameDialogState extends State<LoomNameDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initialName ?? '');

  // The hint shows until the user has typed; after that a validation error
  // (if any) takes its place, so an empty dialog doesn't open with an error.
  bool _edited = false;

  bool get _isRename => widget.initialName != null;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() => Navigator.of(context).pop(_controller.text.trim());

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final error = validateLoomName(_controller.text);
    final showError = _edited && error != null;

    return ShadDialog(
      constraints: dialogConstraints(context),
      title: Text(_isRename ? 'Rename loom' : 'New loom'),
      description: Text(
        _isRename
            ? "Pick a new name. The time on it doesn't change."
            : 'Name the task you want to time.',
      ),
      actions: [
        ShadButton(
          enabled: error == null,
          onPressed: error == null ? _submit : null,
          child: Text(_isRename ? 'Save' : 'Create'),
        ),
        ShadButton.outline(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Name',
              style: theme.textTheme.small.copyWith(
                color: theme.colorScheme.foreground,
              ),
            ),
            const SizedBox(height: 8),
            ShadInput(
              controller: _controller,
              autofocus: true,
              placeholder: const Text('e.g. Deep work'),
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.done,
              onChanged: (_) => setState(() => _edited = true),
              onSubmitted: (_) {
                if (validateLoomName(_controller.text) == null) _submit();
              },
            ),
            const SizedBox(height: 8),
            Text(
              showError ? error : 'Up to $maxLoomNameLength characters.',
              style: showError
                  ? theme.textTheme.small.copyWith(
                      fontSize: 13,
                      color: theme.colorScheme.destructive,
                    )
                  : theme.textTheme.muted.copyWith(
                      fontSize: 13,
                      color: theme.colorScheme.mutedForeground,
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
