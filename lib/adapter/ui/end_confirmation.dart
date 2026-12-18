import 'package:material_ui/material_ui.dart';

class EndConfirmation extends StatelessWidget {
  const EndConfirmation({super.key, required this.sessionNames});

  final List<String> sessionNames;

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(sessionNames.length == 1 ? 'End ${sessionNames.single}?' : 'End ${sessionNames.length} sessions?'),
        content: const Text('This ends the tmux session on the host. Whatever is running in it stops.'),
        actions: [
          TextButton(
            key: const ValueKey('confirm-end'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('End it'),
          ),
          FilledButton(
            key: const ValueKey('keep-running'),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep it running'),
          ),
        ],
      );
}

class DeleteChoice extends StatelessWidget {
  const DeleteChoice({super.key, required this.what});

  final String what;

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text('Delete $what from this phone?'),
        content: const Text('Its tmux sessions can keep running on the host, or be ended too.'),
        actions: [
          TextButton(
            key: const ValueKey('end-it'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('End it too'),
          ),
          FilledButton(
            key: const ValueKey('keep-running'),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep it running'),
          ),
        ],
      );
}
