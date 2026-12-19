import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xterm/xterm.dart';

import 'support/robot.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('TappingTheTerminalPositionsTheCursor across newlines and wrapped Bash input', (tester) async {
    final robot = Robot(tester, 'tap');
    await robot.launch();
    await robot.addFirstSession(command: 'bash --norc');
    await robot.waitForScreen('bash-', visible: true);
    final view = tester.state<TerminalViewState>(find.byType(TerminalView));
    final terminal = view.widget.terminal;
    final input = tester.testTextInput;
    input.enterText('${input.editingState!['text']}echo abcd');
    await robot.waitForScreen('echo abcd', visible: true);
    final first = view.globalCursorRect;
    final cell = first.width;
    final line = first.height;
    terminal.textInput('\x16\nsecond');
    await robot.waitForScreen('second', visible: true);

    Future<void> insert(Offset point, String text) async {
      await tester.tapAt(point);
      await tester.pump();
      input.enterText('${input.editingState!['text']}$text');
    }

    await insert(first.center - Offset(2 * cell, 0), 'X');
    await robot.waitForScreen('echo abXcd', visible: true);
    await insert(view.globalCursorRect.center + Offset((3 - terminal.buffer.cursorX) * cell, line), 'Y');
    await robot.waitForScreen('secYond', visible: true);
    terminal.textInput('\x05${'w' * (terminal.viewWidth - 7)}tail');
    await robot.waitForScreen('tail', visible: true);
    await insert(view.globalCursorRect.center - Offset(cell, line), 'Z');
    await robot.waitForScreen('secZYond');
  });

  testWidgets('TappingTheTerminalPositionsTheCursor sends a click to a mouse-aware program', (tester) async {
    final robot = Robot(tester, 'click');
    await robot.launch();
    await robot.addFirstSession(command: 'opencode');
    await robot.waitForScreen('scrolled to 300', visible: true);
    final view = tester.state<TerminalViewState>(find.byType(TerminalView));
    final render = view.renderTerminal;
    final point = render.getOffset(const CellOffset(6, 3)) + render.cellSize.center(Offset.zero);
    await tester.tapAt(render.localToGlobal(point));
    await robot.waitForScreen('clicked 7,4');
  });

  testWidgets('TypingGoesToTmux: swipe keyboard words reach the prompt once', (tester) async {
    final robot = Robot(tester, 'glide');
    await robot.launch();
    await robot.addFirstSession(name: 'glide');
    robot.currentSession = 'glide';
    await robot.waitForScreen('● ready');
    await tester.tap(find.byKey(const ValueKey('terminal')));
    await tester.pump();
    final input = tester.testTextInput;
    final config = input.setClientArgs!;
    expect(config['inputType']['name'], 'TextInputType.text');
    expect(config['enableSuggestions'], isTrue);
    expect(config['autocorrect'], isFalse);
    expect(config['enableIMEPersonalizedLearning'], isFalse);
    final initial = input.editingState!['text'] as String;
    input.enterText('${initial}hello');
    await tester.pump();
    input.hide();
    await robot.tapKey('toggle-keyboard');
    expect(input.isVisible, isTrue);
    input.enterText('${initial}hello world');
    await tester.pump();
    await robot.tapKey('strip-⏎');
    await robot.waitForScreen('● you said: hello world');
  });

  testWidgets('TheKeyboardCanBeHiddenAndBrought: the strip reopens the Android keyboard after Back', (tester) async {
    final robot = Robot(tester, 'keyboard');
    await robot.launch();
    await robot.addFirstSession();
    await robot.waitForScreen('● ready');
    final toggle = find.byKey(const ValueKey('toggle-keyboard'));
    expect(toggle, findsOneWidget);
    final position = tester.getCenter(toggle);
    expect(tester.getSize(toggle), const Size.square(48));
    await tester.drag(find.byKey(const ValueKey('strip-↑')), const Offset(-300, 0));
    await robot.settle();
    expect(tester.getCenter(toggle), position);

    FocusManager.instance.primaryFocus?.unfocus();
    await robot.settle();
    tester.testTextInput.unregister();
    Future<void> waitForKeyboard(bool visible) async {
      await robot.waitFor(find.byTooltip(visible ? 'Hide keyboard' : 'Show keyboard'));
      await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 5));
      expect(tester.getCenter(toggle).dy, visible ? lessThan(position.dy) : equals(position.dy));
    }

    try {
      await robot.tapKey('toggle-keyboard');
      await waitForKeyboard(true);
      expect((await robot.bench.call('/device/back')).exitCode, 0);
      await waitForKeyboard(false);
      await robot.tapKey('toggle-keyboard');
      await waitForKeyboard(true);
      await robot.tapKey('toggle-keyboard');
      await waitForKeyboard(false);
      await tester.tap(find.byType(TerminalView));
      await waitForKeyboard(true);
    } finally {
      FocusManager.instance.primaryFocus?.unfocus();
      await robot.settle();
      tester.testTextInput.register();
    }
  });

  testWidgets('the strip drives the program: Esc, arrows, Enter, Ctrl+C and Ctrl as a modifier', (tester) async {
    final robot = Robot(tester, 'strip');
    await robot.launch();
    await robot.addFirstSession(name: 'keys', command: 'bash --norc');
    robot.currentSession = 'keys';

    await robot.typeInTerminal('echo one');
    await robot.tapKey('strip-⏎');
    await robot.waitForScreen('one');
    await robot.tapKey('strip-↑');
    await robot.tapKey('strip-⏎');
    await robot.waitForScreen('one\n', occurrences: 4);
    await robot.typeInTerminal('sleep 100');
    await robot.tapKey('strip-⏎');
    await robot.tapKey('strip-^C');
    await robot.tapKey('strip-Ctrl');
    await robot.typeInTerminal('l');

    await robot.waitForScreen('bash-', visible: true);
    await robot.settle();
    expect(await robot.screenText(visible: true), isNot(contains('sleep 100')));
  });

  testWidgets('SendingAComposedMessagePastesThenPressesEnter', (tester) async {
    final robot = Robot(tester, 'compose');
    await robot.launch();
    await robot.addFirstSession(name: 'msg');
    robot.currentSession = 'msg';
    await robot.waitForScreen('● ready');

    await robot.tapKey('message-box-button');
    await robot.type('message-box', 'please explain the failing test');
    await robot.tapKey('message-send');

    await robot.waitForScreen('● you said: please explain the failing test');
  });

  testWidgets('ASwipeIsSentAsTheMouseWheel: in an inline program, tmux history scrolls', (tester) async {
    final robot = Robot(tester, 'swipe-inline');
    await robot.launch();
    await robot.addFirstSession(name: 'inline');
    robot.currentSession = 'inline';
    await robot.waitForScreen('● ready');

    await tester.drag(find.byKey(const ValueKey('terminal')), const Offset(0, 600));
    await robot.settle();

    await robot.waitFor(find.byKey(const ValueKey('back-to-latest')));
    expect(await robot.screenText(visible: true), isNot(contains('● ready')));
    expect(find.byKey(const ValueKey('back-to-latest')), findsOneWidget);
    await robot.tapKey('back-to-latest');
    await robot.waitForScreen('● ready', visible: true);
  });

  testWidgets('ASwipeIsSentAsTheMouseWheel: in a full-screen program, the program scrolls itself', (tester) async {
    final robot = Robot(tester, 'swipe-full');
    await robot.launch();
    await robot.addFirstSession(name: 'full', command: 'opencode');
    robot.currentSession = 'full';
    await robot.waitForScreen('scrolled to 300');

    await tester.drag(find.byKey(const ValueKey('terminal')), const Offset(0, 300));
    await robot.settle();

    await robot.waitForScreen('scrolled to 2');
  });

  testWidgets('TypingWhileScrolledBackReturnsToTheBottom', (tester) async {
    final robot = Robot(tester, 'type-scrolled');
    await robot.launch();
    await robot.addFirstSession(name: 'ts');
    robot.currentSession = 'ts';
    await robot.waitForScreen('● ready');
    await tester.drag(find.byKey(const ValueKey('terminal')), const Offset(0, 600));
    await robot.waitFor(find.byKey(const ValueKey('back-to-latest')));

    await robot.typeInTerminal('back\n');

    await robot.waitForScreen('● you said: back');
  });

  testWidgets('PinchingZoomsTheText and the size is remembered', (tester) async {
    final robot = Robot(tester, 'pinch');
    await robot.launch();
    await robot.addFirstSession(name: 'zoom');
    final before = (await robot.bench.call('/tmux/window-size', {'name': 'zoom'})).stdout.trim();

    final centre = tester.getCenter(find.byKey(const ValueKey('terminal')));
    final a = await tester.startGesture(centre - const Offset(20, 0));
    final b = await tester.startGesture(centre + const Offset(20, 0), pointer: 7);
    await a.moveBy(const Offset(-80, 0));
    await b.moveBy(const Offset(80, 0));
    await a.up();
    await b.up();
    await robot.settle();

    final after = (await robot.bench.call('/tmux/window-size', {'name': 'zoom'})).stdout.trim();
    expect(after, isNot(before));
    await robot.launch();
    await robot.scanFingerprint();
    await robot.waitFor(find.byKey(const ValueKey('terminal')));
    await robot.waitForClients('zoom', 1);
    await robot.settle();
    expect((await robot.bench.call('/tmux/window-size', {'name': 'zoom'})).stdout.trim(), after);
  });

  testWidgets('long-press copies, and the long-press menu pastes', (tester) async {
    final robot = Robot(tester, 'copy');
    await robot.launch();
    await robot.addFirstSession(name: 'cp');
    robot.currentSession = 'cp';
    await robot.waitForScreen('● ready');

    final area = tester.getRect(find.byKey(const ValueKey('terminal')));
    final word = Offset(area.left + 25, area.center.dy);
    await tester.longPressAt(word);
    await robot.settle();
    await robot.tapKey('menu-copy');
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('menu-copy')), findsNothing);
    await tester.longPressAt(word);
    await robot.settle();
    await robot.tapKey('menu-paste');
    await robot.tapKey('strip-⏎');

    await robot.waitForScreen('● you said: history');
  });

  testWidgets('TurningThePhoneKeepsTheAttachment, and landscape has no title bar', (tester) async {
    final robot = Robot(tester, 'rotate');
    await robot.launch();
    await robot.addFirstSession(name: 'turn');
    robot.currentSession = 'turn';
    final portrait = (await robot.bench.call('/tmux/window-size', {'name': 'turn'})).stdout.trim();

    await robot.bench.call('/device/rotate', {'to': 'landscape'});
    addTearDown(() => robot.bench.call('/device/rotate', {'to': 'portrait'}));
    await robot.waitFor(find.byWidgetPredicate((w) => w is MediaQuery && w.data.orientation == Orientation.landscape));
    await robot.settle();

    expect(find.byKey(const ValueKey('title-bar')), findsNothing);
    expect(find.byKey(const ValueKey('toggle-keyboard')).hitTestable(), findsOneWidget);
    final landscape = (await robot.bench.call('/tmux/window-size', {'name': 'turn'})).stdout.trim();
    expect(landscape, isNot(portrait));
    await robot.typeInTerminal('after turn\n');
    await robot.waitForScreen('● you said: after turn');
  });

  testWidgets('TheClientUsedLastSetsTheSize: with the laptop attached the phone sets the size while used',
      (tester) async {
    final robot = Robot(tester, 'laptop');
    await robot.launch();
    await robot.addFirstSession(name: 'shared');
    robot.currentSession = 'shared';
    await robot.bench.call('/tmux/attach-laptop', {'name': 'shared'});
    await robot.waitForClients('shared', 2);
    await robot.bench.call('/tmux/type-on-laptop', {'name': 'shared', 'text': ''});
    await robot.settle(const Duration(seconds: 2));
    expect((await robot.bench.call('/tmux/window-size', {'name': 'shared'})).stdout.trim(), startsWith('200x'));

    await robot.typeInTerminal('x');
    await robot.settle(const Duration(seconds: 2));

    final size = (await robot.bench.call('/tmux/window-size', {'name': 'shared'})).stdout.trim();
    expect(size, isNot(startsWith('200x')));
    expect((await robot.bench.call('/tmux/option', {'name': 'shared', 'option': 'mouse'})).stdout.trim(), 'on');
  });

  testWidgets('TheScreenStaysOnWhileATerminalShows', (tester) async {
    final robot = Robot(tester, 'awake');
    await robot.launch();
    await robot.addFirstSession(name: 'awake');

    await robot.waitForScreenAwake(true);
    await robot.tapKey('detach');
    await robot.waitForScreenAwake(false);
  });

  testWidgets('unicode from the program draws whole', (tester) async {
    final robot = Robot(tester, 'unicode');
    await robot.launch();
    await robot.addFirstSession(name: 'uni');
    robot.currentSession = 'uni';

    await robot.waitForScreen('╭─ claude stand-in ─╮');
    expect(find.textContaining('�'), findsNothing);
  });
}
