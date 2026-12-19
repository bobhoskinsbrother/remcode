import 'strip_keys.dart';

class SwipeReader {
  SwipeReader({required this.lineHeightInPixels});

  static const thresholdInPixels = 12;

  final double lineHeightInPixels;
  double _travelled = 0;
  int _linesSent = 0;
  bool _isScroll = false;

  bool get isScroll => _isScroll;

  int moved(double pixels) {
    _travelled += pixels;
    _isScroll = _isScroll || _travelled.abs() >= thresholdInPixels;
    if (!_isScroll) return 0;
    final lines = (_travelled / lineHeightInPixels).truncate();
    final steps = lines - _linesSent;
    _linesSent = lines;
    return steps;
  }
}

class TerminalTap {
  const TerminalTap({required this.column, required this.row, required this.steps});

  final int column;
  final int row;
  final int steps;

  String get click => '\x1b[<0;$column;${row}M\x1b[<0;$column;${row}m';

  String arrows(CursorKeys mode) {
    final arrow = steps < 0 ? const ArrowKey('←', 'Left', 'D') : const ArrowKey('→', 'Right', 'C');
    return arrow.sequence(mode, ctrl: false) * steps.abs();
  }
}

class MouseWheel {
  const MouseWheel({required this.steps, required this.column, required this.row});

  final int steps;
  final int column;
  final int row;

  String get sequence => '\x1b[<${steps > 0 ? 64 : 65};$column;${row}M' * steps.abs();
}
