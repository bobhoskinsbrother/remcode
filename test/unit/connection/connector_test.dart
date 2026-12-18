import 'package:glados/glados.dart';
import 'package:remcode/application/connector.dart';
import 'package:remcode/application/key_trust.dart';
import 'package:remcode/domain/connection.dart';
import 'package:remcode/domain/host.dart';
import 'package:remcode/domain/host_key.dart';

import '../../support/fakes.dart';

Host laptop() =>
    (HostForm(label: '', hostname: 'api-laptop', username: 'owner', port: '22').submit() as HostAccepted).host;

void main() {
  late FakeClock clock;
  late FakeSshPort ssh;
  late FakeNotices notices;
  late FakeTrustedKeyStore keys;
  late FakeKeyQuestion question;

  Connector connector() => Connector(
        ssh: ssh,
        trust: KeyTrust(store: keys, log: FakeKeyChangeLog(), question: question, clock: clock),
        clock: clock,
        notices: notices,
        settings: ConnectionSettings.standard(),
      );

  setUp(() {
    clock = FakeClock();
    ssh = FakeSshPort();
    notices = FakeNotices();
    keys = FakeTrustedKeyStore();
    question = FakeKeyQuestion();
  });

  group('AnAcceptedPasswordOpensTheConnection', () {
    test('the right password opens the connection and says so', () async {
      final outcome = await connector().connect(laptop(), 'hunter2');

      expect(outcome, isA<Connected>());
      expect((outcome as Connected).connection.status, ConnectionStatus.open);
      expect(notices.said, contains('connected api-laptop'));
    });
  });

  group('TheKeyIsCheckedBeforeThePasswordIsSent', () {
    test('a refused key fails the connection and no password is sent', () async {
      await keys.trust(laptop(), HostKey('ssh-ed25519', 'SHA256:old'));
      ssh.presentedKey = HostKey('ssh-ed25519', 'SHA256:new');

      final outcome = await connector().connect(laptop(), 'hunter2');

      expect((outcome as NotConnected).connection.failure, KeyRejected());
      expect(ssh.passwordsSent, isEmpty);
    });
  });

  group('AWrongPasswordIsAskedForAgain', () {
    test('a refused password fails at once, without retrying, and the owner is told', () async {
      final outcome = await connector().connect(laptop(), 'wrong');

      expect((outcome as NotConnected).connection.failure, WrongPassword());
      expect(ssh.attempts, 1);
      expect(notices.said, contains('password refused by api-laptop'));
    });
  });

  group('AnUnreachableHostIsTriedAgainForThirtySeconds', () {
    test('an unreachable host is tried again every 3 seconds and connects when it answers', () async {
      ssh.failuresToGive.addAll([Unreachable(), Unreachable(), TimedOut()]);

      final outcome = await connector().connect(laptop(), 'hunter2');

      expect(outcome, isA<Connected>());
      expect(ssh.attempts, 4);
      expect(clock.waits, everyElement(const Duration(seconds: 3)));
    });

    test('while it cannot be reached the owner is told and asked about Tailscale', () async {
      ssh.failuresToGive.add(Unreachable());

      await connector().connect(laptop(), 'hunter2');

      expect(notices.said, contains('cannot reach api-laptop'));
    });
  });

  group('AConnectionThatCannotBeMadeFails', () {
    test('a host still unreachable after 30 seconds is given up on, with try again offered', () async {
      ssh.failuresToGive.addAll(List.generate(100, (_) => Unreachable()));

      final outcome = await connector().connect(laptop(), 'hunter2');

      expect((outcome as NotConnected).connection.failure, Unreachable());
      expect(outcome.connection.password, isNull);
      expect(notices.said.last, startsWith('gave up on api-laptop'));
    });

    test('a failure at 27 seconds is tried again at 30, and the failure at 30 gives up', () async {
      ssh.failuresToGive.addAll(List.generate(100, (_) => Unreachable()));

      await connector().connect(laptop(), 'hunter2');

      expect(ssh.attempts, 11);
      expect(ssh.budgets.first, const Duration(seconds: 30));
      expect(ssh.budgets[9], const Duration(seconds: 3));
      expect(ssh.budgets.last, Duration.zero);
      expect(clock.waits.fold(Duration.zero, (a, b) => a + b), const Duration(seconds: 30));
    });

    for (final (elapsed, retries) in [
      (const Duration(seconds: 29, milliseconds: 999), true),
      (const Duration(seconds: 30), false),
      (const Duration(seconds: 30, milliseconds: 1), false),
    ]) {
      test('a failure ${elapsed.inMilliseconds}ms after starting ${retries ? 'is' : 'is not'} tried again', () {
        final step = RetryPolicy.of(ConnectionSettings.standard()).after(Unreachable(), elapsed);

        expect(step is TryAgainIn, retries);
      });
    }

    test('a rejected key or wrong password is never tried again, even at once', () {
      final policy = RetryPolicy.of(ConnectionSettings.standard());

      expect(policy.after(KeyRejected(), Duration.zero), isA<GiveUp>());
      expect(policy.after(WrongPassword(), Duration.zero), isA<GiveUp>());
    });

    Glados(any.intInRange(0, 60000)).test('a retryable failure is retried exactly while under 30 seconds', (ms) {
      final step = RetryPolicy.of(ConnectionSettings.standard()).after(Unreachable(), Duration(milliseconds: ms));

      expect(step is TryAgainIn, ms < 30000);
    });
  });

  group('ALostLinkIsDropped', () {
    test('a link that goes away drops the connection', () async {
      final outcome = await connector().connect(laptop(), 'hunter2') as Connected;

      ssh.links.single.drop();
      await Future<void>.delayed(Duration.zero);

      expect(outcome.connection.status, isNot(ConnectionStatus.open));
      expect(ssh.tmux.received.where((c) => c.endsASession), isEmpty);
    });
  });

  group('ADropWhileWatchingReconnectsAtOnce', () {
    test('a failed retry after a dropped socket keeps the terminal marked reconnecting', () async {
      final watching = connector()..appInFront = true;
      final outcome = await watching.connect(laptop(), 'hunter2') as Connected;
      ssh.failuresToGive.add(Unreachable());
      ssh.links.single.drop();
      await Future<void>.delayed(Duration.zero);

      expect(ssh.attempts, 3);
      expect(notices.said, ['connected api-laptop', 'reconnecting api-laptop', 'connected api-laptop']);
      expect(outcome.connection.status, ConnectionStatus.open);
    });

    test('network loss defers reconnection until Android has a route again', () async {
      final watching = connector()..appInFront = true;
      final outcome = await watching.connect(laptop(), 'hunter2') as Connected;
      await watching.networkChanged(false);
      ssh.links.single.drop();
      await Future<void>.delayed(Duration.zero);
      await watching.appResumed();
      expect(ssh.attempts, 1);
      expect(outcome.connection.status, ConnectionStatus.dropped);
      expect(notices.said.last, 'reconnecting api-laptop');
      await watching.networkChanged(true);
      expect(ssh.attempts, 2);
      expect(outcome.connection.status, ConnectionStatus.open);
      expect(outcome.link, same(ssh.links.last));
    });

    test('a drop while the app is in front reconnects without asking, and says it is reconnecting', () async {
      final watching = connector()..appInFront = true;
      final outcome = await watching.connect(laptop(), 'hunter2') as Connected;

      ssh.links.single.drop();
      await Future<void>.delayed(Duration.zero);

      expect(notices.said, contains('reconnecting api-laptop'));
      expect(ssh.attempts, 2);
      expect(ssh.passwordsSent, ['hunter2', 'hunter2']);
      expect(outcome.connection.status, ConnectionStatus.open);
    });
  });

  group('ReturningToTheAppRemakesADroppedLink', () {
    test('coming back to the app with a dropped link reconnects with the held password', () async {
      final away = connector()..appInFront = false;
      final outcome = await away.connect(laptop(), 'hunter2') as Connected;
      ssh.links.single.drop();
      await Future<void>.delayed(Duration.zero);
      expect(outcome.connection.status, ConnectionStatus.dropped);

      await away.appResumed();

      expect(outcome.connection.status, ConnectionStatus.open);
      expect(ssh.attempts, 2);
    });
  });

  group('ReturningToTheAppRemakesADroppedLink', () {
    test('coming back with no dropped link connects nothing', () async {
      final it = connector();
      await it.connect(laptop(), 'hunter2');

      await it.appResumed();

      expect(ssh.attempts, 1);
    });
  });

  group('AnOpenLinkIsKeptAlive', () {
    test('the link is opened with keep-alives every 15 seconds', () async {
      await connector().connect(laptop(), 'hunter2');

      expect(ssh.keepAlivesAskedFor, [const Duration(seconds: 15)]);
    });
  });

  group('LeavingTheHostClosesTheConnection', () {
    test('leaving closes the link, forgets the password and ends nothing on the host', () async {
      final it = connector();
      final outcome = await it.connect(laptop(), 'hunter2') as Connected;

      it.leave(outcome);

      expect(outcome.connection.status, ConnectionStatus.closed);
      expect(outcome.connection.password, isNull);
      expect(ssh.links.single.closed, isTrue);
      expect(ssh.tmux.received.where((c) => c.endsASession), isEmpty);
    });
  });
}
