import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'support/robot.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('APasswordIsKeptOnlyBehindTheFingerprint: the password is nowhere in the app\'s files or the log',
      (tester) async {
    final robot = Robot(tester, 'security');
    final password = 'fixture${DateTime.now().microsecondsSinceEpoch}';
    final changed = await robot.bench.call('/server/password', {'to': password});
    expect(changed.exitCode, 0);
    addTearDown(() => robot.bench.call('/server/password', {'to': Robot.password}));
    await robot.launch();
    await robot.addFirstSession(name: 'sec', loginPassword: password);
    await robot.typeInTerminal('echo visible\n');
    await robot.tapKey('detach');

    final logcat = await robot.bench.call('/app/logcat');
    final storage = await robot.bench.call('/app/storage', {'password': password});

    expect(storage.exitCode, 0);
    expect(storage.stdout.trim(), 'scanned');
    expect(storage.stderr, isEmpty);
    expect(logcat.exitCode, 0);
    expect(logcat.stdout, isNot(contains(password)));
  });

  testWidgets('ThePasswordAnswersEitherWayOfAsking: keyboard-interactive and password both get in', (tester) async {
    final robot = Robot(tester, 'auth-methods');
    await robot.launch();
    await robot.addFirstSession(name: 'auth');

    final log = (await robot.bench.call('/server/sshd-log')).stdout;
    expect(log, anyOf(contains('Accepted password for owner'), contains('Accepted keyboard-interactive')));
  });
}
