import 'dart:async';
import 'dart:convert';

import '../domain/gestures.dart';
import '../domain/message_box.dart';
import '../domain/session_name.dart';
import '../domain/strip_keys.dart';
import '../domain/terminal_modes.dart';
import '../domain/terminal_size.dart';
import '../domain/text_size.dart';
import '../domain/tmux_command.dart';
import 'ports.dart';

class TerminalSession {
  TerminalSession({
    required this.pty,
    required this.link,
    required this.name,
    required this.clipboard,
    required this.clock,
    required this.screen,
    required this.sizes,
    required this.draw,
    this.onInput,
    required TerminalSize size,
  }) : _size = size {
    _begin();
    ready = _loadTextSize();
  }

  late final Future<void> ready;

  final PtyChannel pty;
  final SshLink link;
  final SessionName name;
  final PhoneClipboard clipboard;
  final Clock clock;
  final ScreenAwake screen;
  final TextSizeStore sizes;
  final void Function(String text) draw;
  final void Function(String text)? onInput;

  final CtrlLatch _ctrl = CtrlLatch();
  final TerminalModes _modes = TerminalModes();
  final MessageBox _messageBox = MessageBox();
  late final StreamSubscription<String> _output;
  TextSize _textSize = TextSize.standard();
  TerminalSize _size;
  bool _scrolledBack = false;
  bool _showsBackToLatest = false;
  Future<void>? _pendingTap;
  bool _left = false;

  bool get ctrlHeld => _ctrl.held;

  bool get scrolledBack => _scrolledBack;

  bool get showsBackToLatest => _showsBackToLatest;

  String get draft => _messageBox.draft;

  TextSize get textSize => _textSize;

  TerminalSize get size => _size;

  CursorKeys get cursorKeys => _modes.cursorKeys;

  Future<void> _loadTextSize() async => _textSize = await sizes.load() ?? _textSize;

  void _begin() {
    screen.keepOn();
    _output = pty.output.transform(const Utf8Decoder(allowMalformed: true)).listen(_drawn);
  }

  void _drawn(String text) {
    if (text.isEmpty) return;
    _modes.read(text);
    if (_scrolledBack) _showsBackToLatest = true;
    draw(text);
  }

  void typed(String text) {
    if (_scrolledBack) {
      typedAndSettled(text);
      return;
    }
    _write(_ctrl.typed(text));
  }

  Future<void> typedAndSettled(String text) async {
    if (_scrolledBack) await backToLatest();
    _write(_ctrl.typed(text));
  }

  void tapKey(StripKey key) {
    final sent = _ctrl.keyTapped(key, _modes.cursorKeys);
    if (sent.isNotEmpty) _write(sent);
  }

  void _write(String text) {
    onInput?.call(text);
    final pending = _pendingTap;
    if (pending == null) {
      pty.write(text);
      return;
    }
    pending.then((_) {
      if (!_left && link.isUp) pty.write(text);
    });
  }

  Future<void> tapped({required int column, required int row, required int steps}) {
    if (_left || !link.isUp || _scrolledBack || row < 1 || row >= size.rows || column < 1 || column > size.columns) {
      return Future.value();
    }
    final tap = TerminalTap(column: column, row: row, steps: steps);
    final pending = _sendTap(tap, _pendingTap);
    _pendingTap = pending;
    pending.then((_) {
      if (_pendingTap == pending) _pendingTap = null;
    });
    return pending;
  }

  Future<void> _sendTap(TerminalTap tap, Future<void>? previous) async {
    if (previous != null) await previous;
    if (_left || !link.isUp || _scrolledBack) return;
    final CommandResult result;
    try {
      result = await link.run(ReadPaneInput(name)).timeout(const Duration(seconds: 2));
    } on Exception {
      return;
    }
    if (_left || !link.isUp || _scrolledBack || !result.succeeded) return;
    final input = result.stdout.trim();
    if (input == '0 1') pty.write(tap.click);
    if (input == '0 0' && tap.steps != 0) pty.write(tap.arrows(cursorKeys));
  }

  void historyShown(bool showing) {
    _scrolledBack = showing;
    _showsBackToLatest = showing;
  }

  Future<void> backToLatest() async {
    await link.run(LeaveHistory(name));
    historyShown(false);
  }

  void swiped({required int steps, required int column, required int row}) {
    final wheel = MouseWheel(steps: steps, column: column, row: row).sequence;
    if (wheel.isNotEmpty) _write(wheel);
  }

  Future<void> composeSend(String text) async {
    if (_messageBox.holdsNothingIn(text)) return;
    _write(_modes.pasted(text));
    await clock.wait(MessageBox.pauseBeforeEnter);
    _write('\r');
    _messageBox.sent();
  }

  void composeDismissed(String text) => _messageBox.dismissed(text);

  Future<void> paste() async {
    final text = await clipboard.paste();
    if (text.isNotEmpty) _write(_modes.pasted(text));
  }

  Future<void> copy(String selection) => clipboard.copy(selection);

  void selectionStarted() {}

  void laidOut(TerminalSize to) {
    if (to == _size) return;
    _size = to;
    pty.resize(to);
  }

  Future<void> pinched(double scale) async {
    _textSize = _textSize.pinched(scale);
    await sizes.save(_textSize);
  }

  void left() {
    _left = true;
    screen.release();
    _output.cancel();
  }
}
