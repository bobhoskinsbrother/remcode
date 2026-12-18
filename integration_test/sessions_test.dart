import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/robot.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('AMissingTmuxSessionIsSetUpFirst: the codex preset starts once and keeps the conversation on return',
      (tester) async {
    final robot = Robot(tester, 'codex');
    await robot.launch();
    await robot.addFirstSession(name: 'project', command: 'codex', usePreset: true);
    robot.currentSession = 'project';
    await robot.waitForScreen('Codex stand-in', visible: true);
    await robot.tapKey('message-box-button');
    await robot.type('message-box', 'review the changes');
    await robot.tapKey('message-send');
    await robot.waitForScreen('Turn 1: review the changes', visible: true);
    await robot.tapKey('detach');
    await robot.waitForClients('project', 0);

    await robot.tapKey('floating-button');
    expect(find.textContaining('· codex ·'), findsOneWidget);
    await robot.tapKey('${Robot.sessionPrefix}project');
    await robot.waitForClients('project', 1);
    await robot.waitForScreen('Turn 1: review the changes', visible: true);
    await robot.typeInTerminal('continue\n');
    await robot.waitForScreen('Turn 2: continue', visible: true);
  });

  testWidgets('ASessionEndsOnlyWhenTheOwnerConfirmsEndingIt: detach, switch, background and drop end nothing',
      (tester) async {
    final robot = Robot(tester, 'never-ends');
    await robot.launch();
    await robot.addFirstSession(name: 'one');
    await robot.tapKey('floating-button');
    await robot.tapKey('add-new-session');
    await robot.tapKey('host-0');
    await robot.type('session-name', 'two');
    await robot.type('session-command', 'claude');
    await robot.type('session-folder', '~');
    await robot.tapKey('session-add');
    await robot.waitForClients('two', 1);

    await robot.tapKey('floating-button');
    await robot.tapKey('${Robot.sessionPrefix}one');
    await robot.waitForClients('one', 1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await robot.settle();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await robot.bench.call('/server/cut-connections');
    await robot.waitFor(find.textContaining('reconnecting'));
    await robot.waitForClients('one', 1);
    await robot.tapKey('detach');

    expect(await robot.bench.tmuxSessions(), containsAll(['one', 'two']));
  });

  testWidgets('APickedRunningSessionFillsInItsCommandAndFolder: a session started on the laptop is taken over',
      (tester) async {
    final robot = Robot(tester, 'adopt');
    await robot.bench.call('/tmux/new', {'name': 'laptop-work', 'command': 'opencode', 'folder': '~/Code/web'});
    await robot.launch();
    await robot.addFirstSession(name: 'seed');

    await robot.tapKey('floating-button');
    await robot.tapKey('add-new-session');
    await robot.tapKey('host-0');
    await robot.tapKey('running-laptop-work');
    await robot.settle();

    final command = tester.widget<TextField>(find.byKey(const ValueKey('session-command')));
    final folder = tester.widget<TextField>(find.byKey(const ValueKey('session-folder')));
    expect(command.controller!.text, 'opencode');
    expect(folder.controller!.text, '/home/owner/Code/web');
    await robot.tapKey('session-add');

    robot.currentSession = 'laptop-work';
    await robot.waitForScreen('opencode stand-in');
  });

  testWidgets('DeletingASessionKeepsItsTmuxSessionByDefault and DeletingASessionCanEndItsTmuxSessionToo',
      (tester) async {
    final robot = Robot(tester, 'delete');
    await robot.launch();
    await robot.addFirstSession(name: 'keep');
    await robot.tapKey('detach');

    await robot.tapKey('floating-button');
    await tester.longPress(find.text('keep'));
    await robot.settle();
    await robot.tapKey('row-delete');
    await robot.tapKey('keep-running');
    expect(await robot.bench.tmuxSessions(), contains('keep'));

    await robot.bench.call('/tmux/new', {'name': 'gone', 'command': 'claude'});
    await robot.tapKey('floating-button');
    await robot.tapKey('host-0');
    await robot.tapKey('running-gone');
    await robot.settle();
    await robot.tapKey('session-add');
    await robot.waitForClients('gone', 1);
    await robot.tapKey('floating-button');
    await tester.longPress(find.byKey(const ValueKey('${Robot.sessionPrefix}gone')));
    await robot.settle();
    await robot.tapKey('row-delete');
    await robot.tapKey('end-it');
    await robot.tapKey('confirm-end');

    await robot.waitForEnd('gone');
    expect(await robot.bench.tmuxSessions(), contains('keep'));
  });

  testWidgets('EndingFromTheListKeepsThePhonesEntry: end, then opening sets up a fresh session', (tester) async {
    final robot = Robot(tester, 'end-from-list');
    await robot.launch();
    await robot.addFirstSession(name: 'fresh');
    await robot.tapKey('floating-button');
    await tester.longPress(find.byKey(const ValueKey('${Robot.sessionPrefix}fresh')));
    await robot.settle();
    await robot.tapKey('row-end');
    await robot.tapKey('confirm-end');

    await robot.waitForEnd('fresh');
    await robot.waitFor(find.text('Open session'));
    await tester.pumpAndSettle();
    await robot.tapKey('floating-button');
    await robot.waitFor(find.byKey(const ValueKey('${Robot.sessionPrefix}fresh')).hitTestable());

    await robot.tapKey('${Robot.sessionPrefix}fresh');
    await robot.waitFor(find.byKey(const ValueKey('terminal')));
    await robot.waitForClients('fresh', 1);
    robot.currentSession = 'fresh';
    await robot.waitForScreen('claude stand-in');
  });

  testWidgets('AMissingFolderStopsTheSetUp: the owner is told and taken to edit', (tester) async {
    final robot = Robot(tester, 'missing-folder');
    await robot.launch();
    await robot.addFirstSession(name: 'nofolder', folder: '~/Code/not-there', expectTerminal: false);

    await robot.waitFor(find.textContaining('not found'));
    await robot.waitFor(find.byKey(const ValueKey('session-folder')));
    expect(await robot.bench.tmuxSessions(), isNot(contains('nofolder')));
  });

  testWidgets('NoTmuxOnTheHostStopsTheOpening', (tester) async {
    final robot = Robot(tester, 'no-tmux');
    await robot.bench.call('/tmux/hide');
    addTearDown(() => robot.bench.call('/tmux/restore'));
    await robot.launch();

    await robot.addFirstSession(name: 'notmux', expectTerminal: false);

    await robot.waitFor(find.textContaining("tmux isn't installed on Bench"));
  });

  testWidgets('AMissingCommandIsTheShellsToReport', (tester) async {
    final robot = Robot(tester, 'no-command');
    await robot.launch();
    await robot.addFirstSession(name: 'nocmd', command: 'not-an-llm');
    robot.currentSession = 'nocmd';

    await robot.waitForScreen('not found');
  });

  testWidgets('DeletingAHostDeletesItsSessions and ends them only on a confirmed yes', (tester) async {
    final robot = Robot(tester, 'delete-host');
    await robot.launch();
    await robot.addFirstSession(name: 'hosted');
    await robot.tapKey('detach');

    await robot.tapKey('floating-button');
    await robot.tapKey('add-new-session');
    await tester.longPress(find.byKey(const ValueKey('host-0')));
    await robot.settle();
    await robot.tapKey('host-delete');
    await robot.tapKey('keep-running');
    await robot.waitFor(find.byKey(const ValueKey('host-0')), absent: true);

    expect(await robot.bench.tmuxSessions(), contains('hosted'));
    expect(find.byKey(const ValueKey('host-0')), findsNothing);
    expect(find.text('hosted'), findsNothing);
  });
}
