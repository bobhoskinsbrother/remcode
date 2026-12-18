import 'strip_keys.dart';

class TerminalModes {
  CursorKeys cursorKeys = CursorKeys.normal;
  bool bracketedPaste = false;
  String _tail = '';

  static const _cursorKeysOn = '\x1b[?1h';
  static const _cursorKeysOff = '\x1b[?1l';
  static const _pasteOn = '\x1b[?2004h';
  static const _pasteOff = '\x1b[?2004l';

  void read(String output) {
    final text = _tail + output;
    _cursorKeysFrom(text);
    _pasteFrom(text);
    _tail = text.length > 8 ? text.substring(text.length - 8) : text;
  }

  void _cursorKeysFrom(String text) {
    final on = text.lastIndexOf(_cursorKeysOn);
    final off = text.lastIndexOf(_cursorKeysOff);
    if (on != off) cursorKeys = on > off ? CursorKeys.application : CursorKeys.normal;
  }

  void _pasteFrom(String text) {
    final on = text.lastIndexOf(_pasteOn);
    final off = text.lastIndexOf(_pasteOff);
    if (on != off) bracketedPaste = on > off;
  }

  String pasted(String text) => bracketedPaste ? '\x1b[200~$text\x1b[201~' : text;
}
