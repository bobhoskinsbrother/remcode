import 'package:xterm/xterm.dart';

class TerminalPrompt {
  TerminalPrompt(this.terminal);

  final Terminal terminal;
  Buffer get buffer => terminal.buffer;
  BufferLine? _input;
  static final _prompt = RegExp(r'^(?:\s*[›❯>]|[^\s]*[$#%]) ');
  static final _divider = RegExp(r'^\s*[─━]{3,}');

  void typed(String text) {
    if (text.contains('\r') || text.contains('\x03')) {
      _input = null;
      return;
    }
    if (text.isEmpty || text.startsWith('\x1b') && !text.startsWith('\x1b[200~')) return;
    if (_input?.attached != true) _input = buffer.currentLine;
  }

  int stepsTo(CellOffset cell) {
    final cursor = CellOffset(buffer.cursorX, buffer.absoluteCursorY);
    final backward = cell.isBefore(cursor);
    final from = backward ? cell : cursor;
    final to = backward ? cursor : cell;
    final first = _start(from.y);
    final prefix = _prefix(first);
    final indent = prefix.contains('›') || prefix.contains('❯') ? prefix.runes.length : 0;
    final editing = prefix.isNotEmpty || buffer.lines[first] == _input;
    var steps = 0;
    for (var y = from.y; y <= to.y; y++) {
      final line = buffer.lines[y];
      final end = line.getTrimmedLength(line.length);
      if (y > from.y) {
        if (_prefix(y).isNotEmpty || _divider.hasMatch(line.getText())) return 0;
        if (!backward && y == to.y && end == 0) return 0;
        if (!_wrapped(y)) {
          if (!editing) return 0;
          steps++;
        }
      }
      final start = y == first ? prefix.runes.length : indent;
      final left = y == from.y ? from.x.clamp(start, line.length) : start;
      final right = y == to.y ? to.x.clamp(0, end) : end;
      for (var x = left; x < right; x++) {
        if (x + 1 == line.length || line.getWidth(x) != 2) steps++;
      }
    }
    return backward ? -steps : steps;
  }

  int _start(int row) {
    var first = row;
    while (first > buffer.scrollBack && _prefix(first).isEmpty && buffer.lines[first] != _input) {
      first--;
    }
    return first;
  }

  String _prefix(int row) => _prompt.firstMatch(buffer.lines[row].getText())?.group(0) ?? '';

  bool _wrapped(int row) {
    final previous = buffer.lines[row - 1];
    return buffer.lines[row].isWrapped || previous.getTrimmedLength(previous.length) == previous.length;
  }
}
