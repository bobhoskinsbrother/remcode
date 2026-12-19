import 'dart:convert';

import 'package:glados/glados.dart';
import 'package:remcode/application/ports.dart';
import 'package:remcode/application/terminal_session.dart';
import 'package:remcode/domain/connection_state.dart';
import 'package:remcode/domain/message_box.dart';
import 'package:remcode/domain/session_name.dart';
import 'package:remcode/domain/strip_keys.dart';
import 'package:remcode/domain/terminal_size.dart';
import 'package:remcode/domain/text_size.dart';
import 'package:remcode/domain/title_bar.dart';
import 'package:remcode/domain/tmux_command.dart';

import '../../support/fakes.dart';

class FakeTextSizeStore implements TextSizeStore {
  TextSize? saved;

  @override
  Future<TextSize?> load() async => saved;

  @override
  Future<void> save(TextSize size) async => saved = size;
}

void main() {
  late FakePty pty;
  late FakeTmuxHost tmux;
  late FakeSshLink link;
  late FakeClipboard clipboard;
  late FakeClock clock;
  late FakeScreenAwake screen;
  late FakeTextSizeStore sizes;
  late List<String> drawn;

  Future<TerminalSession> session() async {
    final started = TerminalSession(
      pty: pty,
      link: link,
      name: SessionName('api'),
      clipboard: clipboard,
      clock: clock,
      screen: screen,
      sizes: sizes,
      draw: drawn.add,
      size: pty.size,
    );
    await started.ready;
    return started;
  }

  setUp(() {
    pty = FakePty(TerminalSize(columns: 45, rows: 30));
    tmux = FakeTmuxHost()..sessions['api'] = FakeTmuxSession('api');
    link = FakeSshLink(tmux);
    clipboard = FakeClipboard();
    clock = FakeClock();
    screen = FakeScreenAwake();
    sizes = FakeTextSizeStore();
    drawn = [];
  });

  String sent() => pty.received.toString();

  group('config defaults', () {
    test('Enter waits 150ms after a pasted message', () {
      expect(MessageBox.pauseBeforeEnter, const Duration(milliseconds: 150));
    });
  });

  group('TypingGoesToTmux', () {
    test('typed text goes to the pty as typed', () async {
      (await session()).typed('hello');

      expect(sent(), 'hello');
    });
  });

  group('AHeldCtrlAppliesToTheNextKeyOnly', () {
    test('Ctrl then r sends Ctrl+R and lets go', () async {
      final it = await session();

      it.tapKey(StripKeys.standard().first);
      it.typed('r');
      it.typed('r');

      expect(sent(), '\x12r');
      expect(it.ctrlHeld, isFalse);
    });

    test('Ctrl then a strip arrow sends the ctrl arrow and lets go', () async {
      final it = await session();
      final left = StripKeys.standard().firstWhere((k) => k.label == '←');

      it.tapKey(StripKeys.standard().first);
      it.tapKey(left);

      expect(sent(), '\x1b[1;5D');
      expect(it.ctrlHeld, isFalse);
    });
  });

  group('AStripKeySendsItsKey', () {
    test('arrows follow the cursor key mode the program switched on', () async {
      final it = await session();
      final up = StripKeys.standard().firstWhere((k) => k.label == '↑');

      pty.emit('\x1b[?1h');
      await Future<void>.delayed(Duration.zero);
      it.tapKey(up);

      expect(sent(), '\x1bOA');
    });
  });

  group('OutputIsDecodedAcrossChunks', () {
    test('a character split across two packets is drawn once, whole', () async {
      await session();
      final bytes = utf8.encode('╭─ ok 😀');

      pty.emitBytes(bytes.sublist(0, 2));
      pty.emitBytes(bytes.sublist(2));
      await Future<void>.delayed(Duration.zero);

      expect(drawn.join(), '╭─ ok 😀');
      expect(drawn.join(), isNot(contains('�')));
    });

    Glados(any.intInRange(0, 12)).test('a split at any byte gives the same text', (at) async {
      drawn = [];
      pty = FakePty(TerminalSize(columns: 45, rows: 30));
      await session();
      final bytes = utf8.encode('é😀╭a');
      final cut = at.clamp(0, bytes.length);

      pty.emitBytes(bytes.sublist(0, cut));
      pty.emitBytes(bytes.sublist(cut));
      await Future<void>.delayed(Duration.zero);

      expect(drawn.join(), 'é😀╭a');
    });
  });

  group('TmuxShowingHistoryIsScrolledBack', () {
    test('tmux reporting its history shown marks the terminal scrolled back, and back', () async {
      final it = await session();

      it.historyShown(true);
      expect(it.scrolledBack, isTrue);
      expect(it.showsBackToLatest, isTrue);
      it.historyShown(false);
      expect(it.scrolledBack, isFalse);
      expect(it.showsBackToLatest, isFalse);
    });
  });

  group('NewOutputLeavesTheOwnerWhereTheyAre', () {
    test('output while scrolled back keeps the view and shows back to latest', () async {
      final it = await session();
      it.historyShown(true);

      pty.emit('more output');
      await Future<void>.delayed(Duration.zero);

      expect(it.showsBackToLatest, isTrue);
      expect(it.scrolledBack, isTrue);
    });

    test('back to latest is not shown when not scrolled back', () async {
      final it = await session();

      pty.emit('output');
      await Future<void>.delayed(Duration.zero);

      expect(it.showsBackToLatest, isFalse);
    });
  });

  group('TypingWhileScrolledBackReturnsToTheBottom', () {
    test('typing while scrolled back leaves history first, then sends the keys', () async {
      final it = await session();
      it.historyShown(true);

      await it.typedAndSettled('y');

      expect(tmux.received.whereType<LeaveHistory>(), hasLength(1));
      expect(it.scrolledBack, isFalse);
      expect(sent(), 'y');
    });
  });

  group('TappingBackToLatestReturnsToTheBottom', () {
    test('back to latest leaves history', () async {
      final it = await session();
      it.historyShown(true);

      await it.backToLatest();

      expect(tmux.received.whereType<LeaveHistory>(), hasLength(1));
      expect(it.scrolledBack, isFalse);
      expect(it.showsBackToLatest, isFalse);
    });
  });

  group('TappingTheTerminalPositionsTheCursor', () {
    test('left and right use the current cursor mode before the next typed character', () async {
      final it = await session();
      final moving = it.tapped(column: 2, row: 3, steps: -2);
      it.typed('x');
      await moving;
      pty.emit('\x1b[?1h');
      await Future<void>.delayed(Duration.zero);
      await it.tapped(column: 4, row: 3, steps: 1);
      expect(sent(), '\x1b[D\x1b[Dx\x1bOC');
    });

    test('a mouse-aware program gets one press and release without arrows', () async {
      tmux.sessions['api']!.acceptsMouse = true;
      final it = await session();
      await it.tapped(column: 7, row: 4, steps: -2);
      expect(sent(), '\x1b[<0;7;4M\x1b[<0;7;4m');
    });

    test('history, a disconnected host and the status bar receive nothing', () async {
      final it = await session();
      it.historyShown(true);
      await it.tapped(column: 1, row: 2, steps: 4);
      it.historyShown(false);
      await it.tapped(column: 1, row: it.size.rows, steps: 4);
      link.drop();
      await it.tapped(column: 1, row: 2, steps: 4);
      expect(sent(), isEmpty);
      expect(tmux.received, isEmpty);
    });

    test('a failed pane query leaves the next keystroke alone', () async {
      final it = await session();
      tmux.tmuxInstalled = false;
      final moving = it.tapped(column: 1, row: 2, steps: -5);
      it.typed('x');
      await moving;
      expect(sent(), 'x');
    });
  });

  group('ASwipeIsSentAsTheMouseWheel', () {
    test('a swipe of two lines sends two wheel-up events at the touch', () async {
      final it = await session();

      it.swiped(steps: 2, column: 3, row: 4);

      expect(sent(), '\x1b[<64;3;4M\x1b[<64;3;4M');
    });
  });

  group('SendingAComposedMessagePastesThenPressesEnter', () {
    test('Send pastes the message, waits, then presses Enter, and empties the draft', () async {
      final it = await session();

      await it.composeSend('fix the failing test');

      expect(sent(), 'fix the failing test\r');
      expect(clock.waits, [const Duration(milliseconds: 150)]);
      expect(it.draft, '');
    });

    test('Send uses a bracketed paste when the program asked for one', () async {
      final it = await session();
      pty.emit('\x1b[?2004h');
      await Future<void>.delayed(Duration.zero);

      await it.composeSend('line one\nline two');

      expect(sent(), '\x1b[200~line one\nline two\x1b[201~\r');
    });

    test('a one-character message is sent', () async {
      final it = await session();

      await it.composeSend('y');

      expect(sent(), 'y\r');
    });

    test('a very large message is sent whole', () async {
      final it = await session();
      final big = 'x' * 100000;

      await it.composeSend(big);

      expect(sent(), '$big\r');
    });
  });

  group('AnEmptyMessageSendsNothing', () {
    test('Send with an empty message sends nothing at all', () async {
      final it = await session();

      await it.composeSend('');

      expect(sent(), isEmpty);
      expect(clock.waits, isEmpty);
    });
  });

  group('ClosingTheSheetKeepsTheDraft', () {
    test('closing the message box keeps what was written for next time', () async {
      final it = await session();

      it.composeDismissed('half a thought');

      expect(it.draft, 'half a thought');
    });
  });

  group('PastingSendsTheClipboard', () {
    test('paste sends the clipboard', () async {
      final it = await session();
      clipboard.held = 'git status';

      await it.paste();

      expect(sent(), 'git status');
    });
  });

  group('CopyingPutsTheSelectionOnTheClipboard', () {
    test('copy puts the selection on the clipboard and sends nothing', () async {
      final it = await session();

      await it.copy('/home/owner/Code/api/lib/main.dart');

      expect(clipboard.held, '/home/owner/Code/api/lib/main.dart');
      expect(sent(), isEmpty);
    });
  });

  group('LongPressingSelectsAWord', () {
    test('selecting sends nothing to the host', () async {
      final it = await session();

      it.selectionStarted();

      expect(sent(), isEmpty);
      expect(tmux.received, isEmpty);
    });
  });

  group('ANewSizeIsTaken', () {
    test('a new laid-out size is sent to the pty', () async {
      final it = await session();

      it.laidOut(TerminalSize(columns: 90, rows: 20));

      expect(pty.resizes, [TerminalSize(columns: 90, rows: 20)]);
      expect(it.size, TerminalSize(columns: 90, rows: 20));
    });

    test('the same size again sends nothing', () async {
      final it = await session();

      it.laidOut(TerminalSize(columns: 45, rows: 30));

      expect(pty.resizes, isEmpty);
    });
  });

  group('TurningThePhoneKeepsTheAttachment', () {
    test('turning resizes and keeps the same pty open', () async {
      final it = await session();

      it.laidOut(TerminalSize(columns: 100, rows: 12));

      expect(pty.closedByPhone, isFalse);
      expect(link.ptys, isEmpty);
    });
  });

  group('ANewTerminalUsesTheSavedFont', () {
    test('a new terminal uses the saved size, or 13 points', () async {
      expect((await session()).textSize.points, 13);

      sizes.saved = TextSize(18);
      expect((await session()).textSize.points, 18);
    });
  });

  group('PinchingZoomsTheText', () {
    test('a pinch changes the size and it is remembered for every session', () async {
      final it = await session();

      await it.pinched(1.5);

      expect(it.textSize.points, closeTo(19.5, 0.001));
      expect(sizes.saved!.points, closeTo(19.5, 0.001));
    });
  });

  group('TheScreenStaysOnWhileATerminalShows', () {
    test('the screen is kept on while in a session and let go after', () async {
      final it = await session();
      expect(screen.keptOn, isTrue);

      it.left();

      expect(screen.keptOn, isFalse);
    });
  });

  group('PortraitShowsTheTitleBar', () {
    test('upright the title bar shows the session, its host and the connection state', () {
      final bar = TitleBar(orientation: Orientation.portrait, sessionName: 'api', hostName: 'Laptop', state: Connected());

      expect(bar.isShown, isTrue);
      expect(bar.text, ['api', 'Laptop', 'connected']);
    });

    test('the three connection states read as connected, reconnecting and cannot reach', () {
      expect(Connected().label, 'connected');
      expect(Reconnecting().label, 'reconnecting');
      expect(CannotReach().label, "can't reach");
    });
  });

  group('LandscapeHasNoTitleBar', () {
    test('held sideways there is no title bar', () {
      final bar = TitleBar(orientation: Orientation.landscape, sessionName: 'api', hostName: 'Laptop', state: Connected());

      expect(bar.isShown, isFalse);
    });
  });

  group('LandscapeStillShowsTroubleOnTheTerminal', () {
    test('sideways, reconnecting and cannot reach show on the terminal; connected shows nothing', () {
      expect(Connected().showsOnTerminalWithoutTitleBar, isFalse);
      expect(Reconnecting().showsOnTerminalWithoutTitleBar, isTrue);
      expect(CannotReach().showsOnTerminalWithoutTitleBar, isTrue);
    });

    test('Orientation values compare as themselves', () {
      expect(Orientation.portrait == Orientation.portrait, isTrue);
      expect(Orientation.portrait == Orientation.landscape, isFalse);
    });
  });
}
