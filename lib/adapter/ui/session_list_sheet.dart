import 'package:material_ui/material_ui.dart';

import '../../application/session_switcher.dart';
import 'theme.dart';

class SessionListSheet extends StatelessWidget {
  const SessionListSheet({
    super.key,
    required this.list,
    required this.onChoose,
    required this.onAdd,
    required this.onEdit,
    required this.onDelete,
    required this.onEnd,
  });

  final SessionList list;
  final void Function(String id) onChoose;
  final VoidCallback onAdd;
  final void Function(String id) onEdit;
  final void Function(String id) onDelete;
  final void Function(String id) onEnd;

  @override
  Widget build(BuildContext context) {
    const palette = Palette();
    return SafeArea(
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          for (final row in list.rows)
            GestureDetector(
              key: ValueKey('session-${row.id}'),
              onLongPressUp: () => _showRowActions(context, row.id),
              child: ListTile(
                leading: Icon(Icons.terminal, color: palette.accent),
                title: Text(row.name, style: TextStyle(fontFamily: palette.mono, fontWeight: FontWeight.w600)),
                subtitle: Text('${row.hostName} · ${row.command} · ${row.lastConnected}',
                    style: TextStyle(color: palette.muted)),
                onTap: () => onChoose(row.id),
                trailing: IconButton(
                  tooltip: 'Session options',
                  onPressed: () => _showRowActions(context, row.id),
                  icon: const Icon(Icons.more_vert),
                ),
              ),
            ),
          Divider(color: palette.line),
          ListTile(
            key: const ValueKey('add-new-session'),
            leading: Icon(Icons.add, color: palette.accent),
            title: const Text('Add new session'),
            onTap: onAdd,
          ),
        ],
      ),
    );
  }

  void _showRowActions(BuildContext context, String id) => showModalBottomSheet<void>(
        context: context,
        builder: (sheet) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                key: const ValueKey('row-edit'),
                leading: const Icon(Icons.edit),
                title: const Text('Edit'),
                onTap: () => _then(sheet, () => onEdit(id)),
              ),
              ListTile(
                key: const ValueKey('row-delete'),
                leading: const Icon(Icons.delete_outline),
                title: const Text('Delete'),
                onTap: () => _then(sheet, () => onDelete(id)),
              ),
              ListTile(
                key: const ValueKey('row-end'),
                leading: const Icon(Icons.stop_circle_outlined),
                title: const Text('End session'),
                onTap: () => _then(sheet, () => onEnd(id)),
              ),
            ],
          ),
        ),
      );

  void _then(BuildContext sheet, VoidCallback action) {
    Navigator.of(sheet).pop();
    action();
  }
}
