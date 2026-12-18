import 'package:material_ui/material_ui.dart';

class PasswordField extends StatefulWidget {
  const PasswordField({super.key, required this.onSubmitted});

  final void Function(String password) onSubmitted;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const ValueKey('password-field'),
            controller: _controller,
            obscureText: true,
            enableSuggestions: false,
            autocorrect: false,
            keyboardType: TextInputType.visiblePassword,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Password'),
            onSubmitted: widget.onSubmitted,
          ),
          const SizedBox(height: 16),
          FilledButton(
            key: const ValueKey('password-submit'),
            onPressed: () => widget.onSubmitted(_controller.text),
            child: const Text('Connect'),
          ),
        ],
      );
}
