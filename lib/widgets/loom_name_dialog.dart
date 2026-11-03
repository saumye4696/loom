import 'package:flutter/material.dart';
import 'package:loom/models/loom.dart';

/// Asks for a loom name. Pass [initialName] to rename an existing loom.
///
/// Returns the trimmed name, or `null` if the user cancelled.
Future<String?> showLoomNameDialog(BuildContext context, {String? initialName}) {
  return showDialog<String>(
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

  // The error text only appears once the user has typed, so an empty field
  // doesn't greet them with "Name can't be empty".
  bool _edited = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() => Navigator.of(context).pop(_controller.text.trim());

  @override
  Widget build(BuildContext context) {
    final error = validateLoomName(_controller.text);
    final isRename = widget.initialName != null;

    return AlertDialog(
      title: Text(isRename ? 'Rename loom' : 'New loom'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        textInputAction: TextInputAction.done,
        decoration: InputDecoration(
          labelText: 'Name',
          errorText: _edited ? error : null,
        ),
        onChanged: (_) => setState(() => _edited = true),
        onSubmitted: (_) {
          if (validateLoomName(_controller.text) == null) _submit();
        },
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: error == null ? _submit : null,
          child: const Text('Save'),
        ),
      ],
    );
  }
}
