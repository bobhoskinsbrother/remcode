import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

class TerminalKeyboard with TextInputClient {
  TerminalKeyboard(this.send) {
    focus.addListener(_focusChanged);
  }

  final ValueChanged<String> send;
  final focus = FocusNode();
  TextInputConnection? _connection;

  static const _start = TextEditingValue(text: ' ', selection: TextSelection.collapsed(offset: 1));
  static const _config = TextInputConfiguration(
    inputType: TextInputType.text,
    enableSuggestions: true,
    autocorrect: false,
    enableIMEPersonalizedLearning: false,
    smartDashesType: SmartDashesType.disabled,
    smartQuotesType: SmartQuotesType.disabled,
  );

  @override
  TextEditingValue currentTextEditingValue = _start;

  @override
  AutofillScope? get currentAutofillScope => null;

  void _focusChanged() {
    if (focus.hasPrimaryFocus) {
      show();
    } else {
      _close();
    }
  }

  void show() {
    if (!focus.hasPrimaryFocus) {
      focus.requestFocus();
      return;
    }
    if (_connection?.attached != true) {
      _connection = TextInput.attach(this, _config);
      reset();
    }
    _connection!.show();
  }

  void reset() {
    currentTextEditingValue = _start;
    if (_connection?.attached ?? false) _connection!.setEditingState(_start);
  }

  @override
  void updateEditingValue(TextEditingValue value) {
    final previous = currentTextEditingValue.text;
    currentTextEditingValue = value;
    if (previous == value.text) return;
    final edit = _TerminalEdit(previous, value.text);
    final text = edit.keys;
    if (text.isNotEmpty) send(text);
    if (value.text.isEmpty || text.contains('\r') || (value.text.length > 128 && value.composing.isCollapsed)) {
      reset();
    }
  }

  @override
  void performAction(TextInputAction action) {
    if (action == TextInputAction.done || action == TextInputAction.newline) {
      send('\r');
      reset();
    }
  }

  @override
  void connectionClosed() {
    _connection = null;
    currentTextEditingValue = _start;
  }

  void _close() {
    if (_connection?.attached ?? false) _connection!.close();
    connectionClosed();
  }

  void dispose() {
    _close();
    focus.dispose();
  }

  @override
  void performPrivateCommand(String action, Map<String, dynamic> data) {}

  @override
  void updateFloatingCursor(RawFloatingCursorPoint point) {}

  @override
  void showAutocorrectionPromptRect(int start, int end) {}
}

class _TerminalEdit {
  const _TerminalEdit(this.before, this.after);

  final String before;
  final String after;

  String get keys {
    final old = before.characters.iterator;
    final next = after.characters.iterator;
    var shared = 0;
    while (old.moveNext() && next.moveNext() && old.current == next.current) {
      shared += old.current.length;
    }
    final erase = '\x7f' * before.substring(shared).characters.length;
    final insert = after.substring(shared).replaceAll('\r\n', '\r').replaceAll('\n', '\r');
    return '$erase$insert';
  }
}
