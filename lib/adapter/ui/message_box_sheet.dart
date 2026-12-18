import 'package:material_ui/material_ui.dart';

import 'theme.dart';

class MessageBoxSheet extends StatefulWidget {
  const MessageBoxSheet({super.key, required this.draft, required this.onSend, required this.onDismissed});

  final String draft;
  final void Function(String text) onSend;
  final void Function(String text) onDismissed;

  @override
  State<MessageBoxSheet> createState() => _MessageBoxSheetState();
}

class _MessageBoxSheetState extends State<MessageBoxSheet> {
  late final _controller = TextEditingController(text: widget.draft);
  bool _sent = false;

  @override
  void dispose() {
    if (!_sent) widget.onDismissed(_controller.text);
    _controller.dispose();
    super.dispose();
  }

  void _send() {
    _sent = true;
    widget.onSend(_controller.text);
  }

  @override
  Widget build(BuildContext context) {
    const palette = Palette();
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const ValueKey('message-box'),
            controller: _controller,
            autofocus: true,
            autocorrect: true,
            enableSuggestions: true,
            maxLines: null,
            minLines: 3,
            keyboardType: TextInputType.multiline,
            textCapitalization: TextCapitalization.sentences,
            style: TextStyle(color: palette.text),
            decoration: const InputDecoration(hintText: 'Write to the session'),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const ValueKey('message-send'),
            onPressed: _send,
            icon: const Icon(Icons.send),
            label: const Text('Send'),
          ),
        ],
      ),
    );
  }
}
