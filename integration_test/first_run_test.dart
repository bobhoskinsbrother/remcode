import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/robot.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('smoke: open, connect, type, detach, and the session is still running', (tester) async {
    final robot = Robot(tester, 'smoke');
    await robot.launch();

    await robot.addFirstSession();
    await robot.waitForScreen('● ready');
    await robot.typeInTerminal('hello\n');
    await robot.waitForScreen('● you said: hello');
    await robot.tapKey('detach');

    expect(await robot.bench.tmuxSessions(), contains('api'));
    await robot.waitForClients('api', 0);
  });

  testWidgets('AnEmptyAppPointsAtTheButton and NothingSavedAsksForNoFingerprint', (tester) async {
    final robot = Robot(tester, 'empty');
    await robot.launch();

    expect(find.text('Tap the button to add a new session'), findsOneWidget);
    expect(find.byKey(const ValueKey('fingerprint-prompt')), findsNothing);
  });

  testWidgets('first run: new host, password once, fingerprint saves it, a new session runs its command in its folder',
      (tester) async {
    final robot = Robot(tester, 'first-run');
    await robot.launch();

    await robot.addFirstSession(name: 'first', command: 'claude', folder: '~/Code/api');
    robot.currentSession = 'first';

    await robot.waitForScreen('claude stand-in');
    final folder = await robot.bench.call('/tmux/capture', {'name': 'first'});
    expect(folder.exitCode, 0);
    expect((await robot.bench.call('/tmux/option', {'name': 'first', 'option': 'mouse'})).stdout.trim(), 'on');
    expect((await robot.bench.call('/tmux/folder', {'name': 'first'})).stdout.trim(), '/home/owner/Code/api');
  });

  testWidgets('TheFingerprintReturnsToTheLastSession: reopening and scanning goes straight back in', (tester) async {
    final robot = Robot(tester, 'returning');
    await robot.launch();
    await robot.addFirstSession(name: 'back');
    robot.currentSession = 'back';
    await robot.tapKey('detach');

    await robot.launch();
    await robot.waitFor(find.byKey(const ValueKey('fingerprint-prompt')));
    await robot.scanFingerprint();

    await robot.waitFor(find.byKey(const ValueKey('terminal')));
    expect(find.text('back'), findsWidgets);
  });

  testWidgets('TheFingerprintFallsBackToThePhonesPin: a wrong finger offers the PIN, and the PIN gets in',
      (tester) async {
    final robot = Robot(tester, 'pin');
    await robot.launch();
    await robot.addFirstSession(name: 'pin');
    await robot.tapKey('detach');

    await robot.launch();
    await robot.waitFor(find.byKey(const ValueKey('fingerprint-prompt')));
    await Future<void>.delayed(const Duration(seconds: 1));
    for (var i = 0; i < 5; i++) {
      await robot.bench.call('/fingerprint', {'finger': '2'});
      await Future<void>.delayed(const Duration(milliseconds: 600));
    }
    await Future<void>.delayed(const Duration(seconds: 4));
    await robot.bench.call('/pin');

    await robot.waitFor(find.byKey(const ValueKey('terminal')));
  });
}
