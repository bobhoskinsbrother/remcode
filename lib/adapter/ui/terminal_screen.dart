import 'package:flutter/gestures.dart' show kLongPressTimeout;
import 'package:material_ui/material_ui.dart' hide Orientation;
import 'package:material_ui/material_ui.dart' as flutter show Orientation;
import 'package:xterm/xterm.dart';

import '../../domain/gestures.dart';
import '../../domain/strip_keys.dart';
import '../../domain/title_bar.dart';
import 'key_strip.dart';
import 'live_session.dart';
import 'message_box_sheet.dart';
import 'services.dart';
import 'terminal_chrome.dart';
import 'terminal_keyboard.dart';
import 'theme.dart';

class TerminalScreen extends StatefulWidget {
  const TerminalScreen({super.key, required this.services, required this.live, required this.onShowList, required this.onDetach});

  final Services services;
  final LiveSession live;
  final VoidCallback onShowList;
  final VoidCallback onDetach;

  @override
  State<TerminalScreen> createState() => _TerminalScreenState();
}

class _TerminalScreenState extends State<TerminalScreen> {
  LiveSession get live => widget.live;
  Services get services => widget.services;
  late final _keyboard = TerminalKeyboard(live.terminal.textInput);

  @override
  void dispose() {
    _keyboard.dispose();
    super.dispose();
  }

  Orientation _orientation(BuildContext context) =>
      MediaQuery.orientationOf(context) == flutter.Orientation.landscape ? Orientation.landscape : Orientation.portrait;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([live, services.notices]),
        builder: (context, _) {
          final orientation = _orientation(context);
          final keyboardVisible = MediaQuery.viewInsetsOf(context).bottom > 0;
          final bar = TitleBar(
            orientation: orientation,
            sessionName: live.session.name.text,
            hostName: live.session.host.displayName,
            state: services.notices.state,
          );
          final messageButton = IconButton(
            key: const ValueKey('message-box-button'),
            tooltip: 'Write a message',
            icon: const Icon(Icons.edit_note),
            onPressed: () => _openMessageBox(context),
          );
          final detachButton = IconButton(
            key: const ValueKey('detach'),
            tooltip: 'Detach, leaving the session running',
            icon: const Icon(Icons.logout),
            onPressed: widget.onDetach,
          );
          final sessionsButton = Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: SizedBox.square(
              dimension: 48,
              child: FloatingActionButton(
                heroTag: null,
                key: const ValueKey('floating-button'),
                tooltip: 'Sessions',
                elevation: 0,
                backgroundColor: Theme.of(context).colorScheme.surface,
                foregroundColor: Theme.of(context).colorScheme.primary,
                onPressed: widget.onShowList,
                child: const Icon(Icons.layers_outlined),
              ),
            ),
          );
          final actions = [messageButton, detachButton, sessionsButton];
          return Scaffold(
            body: TerminalChrome(
              bar: bar,
              actions: actions,
              child: Column(
                children: [
                  Expanded(child: _TerminalArea(live: live, keyboard: _keyboard)),
                  Row(
                    children: [
                      if (!bar.isShown) ...actions,
                      Expanded(
                        child: KeyStrip(
                          keys: StripKeys.standard(),
                          ctrlHeld: live.terminalSession?.ctrlHeld ?? false,
                          onKey: (key) {
                            _keyboard.reset();
                            live.terminalSession?.tapKey(key);
                            live.redraw();
                          },
                        ),
                      ),
                      SizedBox.square(
                        dimension: 48,
                        child: IconButton(
                          key: const ValueKey('toggle-keyboard'),
                          tooltip: keyboardVisible ? 'Hide keyboard' : 'Show keyboard',
                          icon: Icon(keyboardVisible ? Icons.keyboard_hide_outlined : Icons.keyboard_outlined),
                          color: Theme.of(context).colorScheme.primary,
                          onPressed: keyboardVisible ? _keyboard.hide : _keyboard.show,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      );

  void _openMessageBox(BuildContext context) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (sheet) => MessageBoxSheet(
          draft: live.terminalSession?.draft ?? '',
          onSend: (text) {
            Navigator.of(sheet).pop();
            live.terminalSession?.composeSend(text);
          },
          onDismissed: (text) => live.terminalSession?.composeDismissed(text),
        ),
      );
}

class _TerminalArea extends StatefulWidget {
  const _TerminalArea({required this.live, required this.keyboard});

  final LiveSession live;
  final TerminalKeyboard keyboard;

  @override
  State<_TerminalArea> createState() => _TerminalAreaState();
}

class _TerminalAreaState extends State<_TerminalArea> {
  final Map<int, Offset> _pointers = {};
  final _view = GlobalKey<TerminalViewState>();
  SwipeReader? _swipe;
  Stopwatch? _press;
  Offset _origin = Offset.zero;
  double? _pinchStart;
  double _pinchApplied = 1;

  LiveSession get live => widget.live;

  double get _cellHeight => live.fontSize * 1.2;

  double get _cellWidth => live.fontSize * 0.6;

  void _down(PointerDownEvent event) {
    _pointers[event.pointer] = event.localPosition;
    _press = null;
    if (_pointers.length == 1) {
      _swipe = SwipeReader(lineHeightInPixels: _cellHeight);
      _origin = event.position;
      _press = Stopwatch()..start();
    }
    if (_pointers.length == 2) {
      _swipe = null;
      _pinchStart = _spread;
      _pinchApplied = 1;
    }
  }

  double get _spread {
    final points = _pointers.values.toList();
    return (points[0] - points[1]).distance;
  }

  void _move(PointerMoveEvent event) {
    _pointers[event.pointer] = event.localPosition;
    final start = _pinchStart;
    if (_pointers.length == 2 && start != null && start > 0) {
      final scale = _spread / start;
      live.pinched(scale / _pinchApplied);
      _pinchApplied = scale;
      return;
    }
    final swipe = _swipe;
    if (swipe == null) return;
    final steps = swipe.moved(event.delta.dy);
    if ((event.position - _origin).distance >= SwipeReader.thresholdInPixels) _press = null;
    if (steps != 0) {
      live.terminalSession?.swiped(
        steps: steps,
        column: ((event.localPosition.dx / _cellWidth).floor() + 1).clamp(1, live.terminal.viewWidth),
        row: ((event.localPosition.dy / _cellHeight).floor() + 1).clamp(1, live.terminal.viewHeight - 1),
      );
    }
  }

  void _up(PointerEvent event) {
    _pointers.remove(event.pointer);
    final press = _press;
    _press = null;
    if (event is PointerUpEvent && press != null) {
      if (press.elapsed >= kLongPressTimeout) {
        _showMenu(event.position);
      } else if (live.controller.selection == null) {
        _tap(event.position);
      }
    }
    if (_swipe?.isScroll ?? false) live.checkHistory();
    if (_pointers.length < 2) _pinchStart = null;
    if (_pointers.isEmpty) _swipe = null;
  }

  void _tap(Offset position) {
    final render = _view.currentState!.renderTerminal;
    final cell = render.getCellOffset(render.globalToLocal(position));
    widget.keyboard.show();
    final buffer = live.terminal.buffer;
    if (cell.y < buffer.scrollBack || live.phase != LivePhase.live) return;
    widget.keyboard.reset();
    live.terminalSession?.tapped(
      column: cell.x + 1,
      row: cell.y - buffer.scrollBack + 1,
      steps: live.prompt.stepsTo(cell),
    );
  }

  Future<void> _showMenu(Offset at) async {
    final selection = live.controller.selection;
    final choice = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(at.dx, at.dy, at.dx, at.dy),
      items: [
        if (selection != null) const PopupMenuItem(key: ValueKey('menu-copy'), value: 'copy', child: Text('Copy')),
        const PopupMenuItem(key: ValueKey('menu-paste'), value: 'paste', child: Text('Paste')),
      ],
    );
    final session = live.terminalSession;
    if (session == null) return;
    if (choice == 'copy' && selection != null) {
      await session.copy(live.terminal.buffer.getText(selection));
      live.controller.clearSelection();
    }
    if (choice == 'paste') await session.paste();
  }

  @override
  Widget build(BuildContext context) {
    const palette = Palette();
    return KeyedSubtree(
      key: const ValueKey('terminal'),
      child: Stack(
        children: [
          Positioned.fill(
            child: Listener(
              onPointerDown: _down,
              onPointerMove: _move,
              onPointerUp: _up,
              onPointerCancel: _up,
              child: TerminalView(
                live.terminal,
                key: _view,
                controller: live.controller,
                theme: const TerminalColours().theme,
                textStyle: TerminalStyle(fontSize: live.fontSize, fontFamily: palette.mono),
                hardwareKeyboardOnly: true,
                focusNode: widget.keyboard.focus,
                onKeyEvent: (_, _) {
                  widget.keyboard.reset();
                  return KeyEventResult.ignored;
                },
                autofocus: true,
                simulateScroll: false,
                padding: const EdgeInsets.all(4),
              ),
            ),
          ),
          if (live.terminalSession?.showsBackToLatest ?? false)
            Positioned(
              bottom: 12,
              left: 0,
              right: 0,
              child: Center(
                child: FilledButton.icon(
                  key: const ValueKey('back-to-latest'),
                  onPressed: () async {
                    await live.terminalSession?.backToLatest();
                    live.redraw();
                  },
                  icon: const Icon(Icons.arrow_downward),
                  label: const Text('back to latest'),
                ),
              ),
            ),
          if (live.phase == LivePhase.connecting)
            const Center(child: CircularProgressIndicator()),
          if (live.phase == LivePhase.cannotReach)
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text("Can't reach ${live.session.host.displayName}", style: TextStyle(color: palette.text)),
                  const SizedBox(height: 12),
                  FilledButton(key: const ValueKey('try-again'), onPressed: live.tryAgain, child: const Text('Try again')),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
