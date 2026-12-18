import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/robot.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('AnUnreachableHostIsTriedAgainForThirtySeconds: it connects when the host comes back', (tester) async {
    final robot = Robot(tester, 'unreachable-back');
    await robot.launch();
    await robot.addFirstSession(name: 'wait');
    await robot.tapKey('detach');
    expect((await robot.bench.call('/server/pause')).exitCode, 0);
    addTearDown(() => robot.bench.call('/server/unpause'));

    await robot.tapKey('floating-button');
    await robot.tapKey('${Robot.sessionPrefix}wait');
    await robot.waitFor(find.textContaining("can't reach Bench"), upTo: const Duration(seconds: 25));
    expect((await robot.bench.call('/server/unpause')).exitCode, 0);

    await robot.waitFor(find.textContaining('connected'), upTo: const Duration(seconds: 25));
    await robot.waitForClients('wait', 1);
  });

  testWidgets('AConnectionThatCannotBeMadeFails: after thirty seconds it stops and offers try again', (tester) async {
    final robot = Robot(tester, 'unreachable-gone');
    await robot.launch();
    await robot.addFirstSession(name: 'gone');
    await robot.tapKey('detach');
    await robot.bench.call('/server/pause');
    addTearDown(() => robot.bench.call('/server/unpause'));

    final started = DateTime.now();
    await robot.tapKey('floating-button');
    await robot.tapKey('${Robot.sessionPrefix}gone');
    await robot.waitFor(find.byKey(const ValueKey('try-again')), upTo: const Duration(seconds: 50));

    expect(DateTime.now().difference(started).inSeconds, inInclusiveRange(30, 35));
  });

  testWidgets('ADropWhileWatchingReconnectsAtOnce: the terminal stays and reconnects', (tester) async {
    final robot = Robot(tester, 'drop');
    await robot.launch();
    await robot.addFirstSession(name: 'dropme');
    robot.currentSession = 'dropme';
    await robot.waitForScreen('● ready');

    await robot.bench.call('/server/cut-connections');

    await robot.waitFor(find.textContaining('reconnecting'));
    expect(find.byKey(const ValueKey('terminal')), findsOneWidget);
    await robot.waitFor(find.textContaining('connected'));
    await robot.waitForClients('dropme', 1);
    await robot.typeInTerminal('still here\n');
    await robot.waitForScreen('● you said: still here');
  });

  testWidgets('ADropWhileWatchingReconnectsAtOnce: phone network off and on', (tester) async {
    final robot = Robot(tester, 'network');
    await robot.launch();
    await robot.addFirstSession(name: 'net');
    await robot.bench.call('/device/network', {'to': 'off'});
    addTearDown(() => robot.bench.call('/device/network', {'to': 'on'}));

    await robot.waitFor(find.textContaining('reconnecting'));
    await robot.bench.call('/device/network', {'to': 'on'});

    await robot.waitFor(find.textContaining('connected'), upTo: const Duration(seconds: 30));
    await robot.waitForClients('net', 1);
  });

  testWidgets('ARefusedSavedPasswordIsReplaced: a changed password is asked for and saved', (tester) async {
    final robot = Robot(tester, 'new-password');
    await robot.launch();
    await robot.addFirstSession(name: 'pw');
    await robot.tapKey('detach');
    await robot.bench.call('/server/password', {'to': 'changed1'});
    addTearDown(() => robot.bench.call('/server/password', {'to': Robot.password}));

    await robot.tapKey('floating-button');
    await robot.tapKey('${Robot.sessionPrefix}pw');
    await robot.waitFor(find.textContaining('refused'));
    await robot.type('password-field', 'changed1');
    await robot.tapKey('password-submit');
    await robot.scanFingerprint();

    await robot.waitFor(find.byKey(const ValueKey('terminal')));
    await robot.waitForClients('pw', 1);
  });

  testWidgets('AChangedKeyStopsAndWarns, and ConfirmingTheNewKeyReplacesTheOldAndLogsIt', (tester) async {
    final robot = Robot(tester, 'new-key');
    await robot.launch();
    await robot.addFirstSession(name: 'key');
    await robot.tapKey('detach');
    await robot.bench.call('/server/new-host-key');
    final logBefore = (await robot.bench.call('/server/sshd-log')).stdout;

    await robot.tapKey('floating-button');
    await robot.tapKey('${Robot.sessionPrefix}key');
    await robot.waitFor(find.textContaining('not the computer that answered to Bench before'));
    final logAfterWarning = (await robot.bench.call('/server/sshd-log')).stdout;
    expect(logAfterWarning.substring(logBefore.length), isNot(contains('Accepted password')));
    expect(logAfterWarning.substring(logBefore.length), isNot(contains('Failed password')));

    await robot.tapKey('trust-new-key');
    await robot.tapKey('confirm-new-key');

    await robot.waitFor(find.byKey(const ValueKey('terminal')));
    await robot.waitForClients('key', 1);
  });

  testWidgets('RejectingAKeyEndsTheConnection: cancel sends no password', (tester) async {
    final robot = Robot(tester, 'reject-key');
    await robot.launch();
    await robot.addFirstSession(name: 'rej');
    await robot.tapKey('detach');
    await robot.bench.call('/server/new-host-key');
    final logBefore = (await robot.bench.call('/server/sshd-log')).stdout;

    await robot.tapKey('floating-button');
    await robot.tapKey('${Robot.sessionPrefix}rej');
    await robot.tapKey('cancel-new-key');
    await robot.waitFor(find.byKey(const ValueKey('try-again')));

    final logAfter = (await robot.bench.call('/server/sshd-log')).stdout.substring(logBefore.length);
    expect(logAfter, isNot(contains('password for owner')));
  });
}
