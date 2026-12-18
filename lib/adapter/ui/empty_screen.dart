import 'package:material_ui/material_ui.dart';

class EmptyScreen extends StatelessWidget {
  const EmptyScreen({super.key, required this.onAdd, this.lastSession, this.onResume});

  final VoidCallback onAdd;
  final String? lastSession;
  final VoidCallback? onResume;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final first = lastSession == null;
    return Scaffold(
      appBar: AppBar(title: const Text('remcode')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(32, 16, 32, 88),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.terminal, size: 40, color: theme.colorScheme.primary),
                const SizedBox(height: 16),
                Text(first ? 'No sessions yet' : lastSession!,
                    textAlign: TextAlign.center, style: theme.textTheme.titleLarge),
                const SizedBox(height: 8),
                if (first)
                  Text('Tap the button to add a new session',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant))
                else
                  TextButton.icon(onPressed: onResume, icon: const Icon(Icons.play_arrow), label: const Text('Open session')),
              ],
            ),
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        key: const ValueKey('floating-button'),
        onPressed: onAdd,
        icon: Icon(first ? Icons.add : Icons.layers_outlined),
        label: Text(first ? 'New session' : 'Sessions'),
      ),
    );
  }
}
