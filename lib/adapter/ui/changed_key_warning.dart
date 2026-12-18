import 'package:material_ui/material_ui.dart';

import 'theme.dart';

class ChangedKeyWarning extends StatelessWidget {
  const ChangedKeyWarning({super.key, required this.hostName});

  final String hostName;

  @override
  Widget build(BuildContext context) {
    const palette = Palette();
    return AlertDialog(
      icon: Icon(Icons.warning_amber_rounded, color: palette.warning),
      title: const Text('This is not the same computer'),
      content: Text(
        'This is not the computer that answered to $hostName before. '
        'That happens when it has been reinstalled, and also when another computer '
        'has taken its name on your tailnet. Nothing has been sent to it.',
      ),
      actions: [
        FilledButton(
          key: const ValueKey('cancel-new-key'),
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        TextButton(
          key: const ValueKey('trust-new-key'),
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('I reinstalled it, trust the new one'),
        ),
      ],
    );
  }
}

class NewKeyConfirmation extends StatelessWidget {
  const NewKeyConfirmation({super.key, required this.hostName});

  final String hostName;

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text('Trust the new $hostName?'),
        content: const Text('From now on remcode will connect to the computer answering now, and the change is logged.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
          FilledButton(
            key: const ValueKey('confirm-new-key'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Trust it'),
          ),
        ],
      );
}
