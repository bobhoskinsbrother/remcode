import 'dart:collection';

enum CursorKeys { normal, application }

sealed class StripKey {
  const StripKey(this.label, this.spokenLabel);

  final String label;
  final String spokenLabel;

  bool get isModifier => false;

  String sequence(CursorKeys mode, {required bool ctrl});

  @override
  bool operator ==(Object other) => other is StripKey && other.label == label;

  @override
  int get hashCode => label.hashCode;

  @override
  String toString() => label;
}

class FixedKey extends StripKey {
  const FixedKey(super.label, super.spokenLabel, this.sends);

  final String sends;

  @override
  String sequence(CursorKeys mode, {required bool ctrl}) => sends;
}

class ArrowKey extends StripKey {
  const ArrowKey(super.label, super.spokenLabel, this.letter);

  final String letter;

  @override
  String sequence(CursorKeys mode, {required bool ctrl}) => ctrl
      ? '\x1b[1;5$letter'
      : mode == CursorKeys.application
          ? '\x1bO$letter'
          : '\x1b[$letter';
}

class CtrlKey extends StripKey {
  const CtrlKey() : super('Ctrl', 'Control, applies to the next key');

  @override
  bool get isModifier => true;

  @override
  String sequence(CursorKeys mode, {required bool ctrl}) => '';
}

class StripKeys extends IterableBase<StripKey> {
  StripKeys.standard()
      : _keys = const [
          CtrlKey(),
          FixedKey('Esc', 'Escape', '\x1b'),
          FixedKey('⇧Tab', 'Shift Tab', '\x1b[Z'),
          ArrowKey('↑', 'Up', 'A'),
          ArrowKey('↓', 'Down', 'B'),
          FixedKey('⏎', 'Enter', '\r'),
          FixedKey('^C', 'Control C', '\x03'),
          FixedKey('Tab', 'Tab', '\t'),
          ArrowKey('←', 'Left', 'D'),
          ArrowKey('→', 'Right', 'C'),
        ];

  final List<StripKey> _keys;

  @override
  Iterator<StripKey> get iterator => _keys.iterator;
}

class ControlCharacter {
  const ControlCharacter(this.text);

  final String text;

  String? get value {
    if (text.length != 1) return null;
    final code = text.toUpperCase().codeUnitAt(0);
    return <(bool, String? Function())>[
      (code == 0x3f, () => '\x7f'),
      (code == 0x20, () => '\x00'),
      (code >= 0x40 && code <= 0x5f, () => String.fromCharCode(code & 0x1f)),
      (true, () => null),
    ].firstWhere((rule) => rule.$1).$2();
  }
}

class CtrlLatch {
  bool _held = false;

  bool get held => _held;

  void toggle() => _held = !_held;

  String typed(String text) {
    final sent = _held ? ControlCharacter(text).value ?? text : text;
    _held = false;
    return sent;
  }

  String keyTapped(StripKey key, [CursorKeys mode = CursorKeys.normal]) {
    if (key.isModifier) {
      toggle();
      return '';
    }
    final sent = key.sequence(mode, ctrl: _held);
    _held = false;
    return sent;
  }
}
