import 'package:glados/glados.dart';
import 'package:remcode/domain/connection.dart';
import 'package:remcode/domain/host.dart';

Host laptop() =>
    (HostForm(label: '', hostname: 'api-laptop', username: 'owner', port: '22').submit() as HostAccepted).host;

final start = DateTime.utc(2026, 11, 18, 9);

Connection connecting() => Connection(host: laptop(), password: 'hunter2', startedAt: start);

Connection open() => connecting()..open();

Connection dropped() => open()..drop();

void main() {
  group('config defaults', () {
    final settings = ConnectionSettings.standard();

    test('connecting times out after 15 seconds', () => expect(settings.connectTimeout, const Duration(seconds: 15)));
    test('the handshake times out after 20 seconds', () => expect(settings.handshakeTimeout, const Duration(seconds: 20)));
    test('an open link is kept alive every 15 seconds', () => expect(settings.keepAliveInterval, const Duration(seconds: 15)));
    test('an unreachable host is tried again every 3 seconds', () => expect(settings.tryAgainEvery, const Duration(seconds: 3)));
    test('trying stops after 30 seconds', () => expect(settings.keepTryingFor, const Duration(seconds: 30)));
    test('a phone unlock stands in for the fingerprint for 5 minutes', () => expect(settings.unlockStandsInFor, const Duration(minutes: 5)));
  });

  group('Connection fields', () {
    test('a new connection is connecting, to its host, holding its password, since it started', () {
      final connection = connecting();

      expect(connection.status, ConnectionStatus.connecting);
      expect(connection.host, laptop());
      expect(connection.password, 'hunter2');
      expect(connection.tryingSince, start);
    });
  });

  group('transitions', () {
    test('connecting -> open', () => expect((connecting()..open()).status, ConnectionStatus.open));
    test('connecting -> failed', () => expect((connecting()..fail(Unreachable())).status, ConnectionStatus.failed));
    test('open -> dropped', () => expect((open()..drop()).status, ConnectionStatus.dropped));
    test('open -> closed', () => expect((open()..close()).status, ConnectionStatus.closed));
    test('dropped -> connecting', () => expect((dropped()..reconnect(start)).status, ConnectionStatus.connecting));
    test('dropped -> closed', () => expect((dropped()..close()).status, ConnectionStatus.closed));

    test('an undeclared transition is refused', () {
      expect(() => connecting().drop(), throwsA(isA<IllegalTransition>()));
      expect(() => connecting().close(), throwsA(isA<IllegalTransition>()));
      expect(() => open().open(), throwsA(isA<IllegalTransition>()));
      expect(() => open().reconnect(start), throwsA(isA<IllegalTransition>()));
      expect(() => dropped().open(), throwsA(isA<IllegalTransition>()));
    });

    test('closed and failed are terminal: nothing leaves them', () {
      final closed = open()..close();
      final failed = connecting()..fail(WrongPassword());
      for (final ended in [closed, failed]) {
        expect(() => ended.open(), throwsA(isA<IllegalTransition>()));
        expect(() => ended.drop(), throwsA(isA<IllegalTransition>()));
        expect(() => ended.reconnect(start), throwsA(isA<IllegalTransition>()));
        expect(() => ended.close(), throwsA(isA<IllegalTransition>()));
        expect(() => ended.fail(Unreachable()), throwsA(isA<IllegalTransition>()));
      }
    });
  });

  group('failure is present only when failed', () {
    test('a connection that is not failed has no failure', () {
      expect(connecting().failure, isNull);
      expect(open().failure, isNull);
      expect(dropped().failure, isNull);
    });

    test('AConnectionThatCannotBeMadeFails sets the failure it was given', () {
      final failure = WrongPassword();
      expect((connecting()..fail(failure)).failure, same(failure));
    });
  });

  group('ConnectFailure', () {
    test('failures are told apart by kind', () {
      expect(Unreachable(), isNot(isA<WrongPassword>()));
      expect(Unreachable() == Unreachable(), isTrue);
      expect(Unreachable() == TimedOut(), isFalse);
    });

    test('only an unreachable host or a timeout is worth trying again', () {
      expect(Unreachable().isWorthTryingAgain, isTrue);
      expect(TimedOut().isWorthTryingAgain, isTrue);
      expect(KeyRejected().isWorthTryingAgain, isFalse);
      expect(WrongPassword().isWorthTryingAgain, isFalse);
    });
  });

  group('AnEndedConnectionForgetsItsPassword', () {
    test('a closed connection holds no password', () => expect((open()..close()).password, isNull));
    test('a failed connection holds no password', () => expect((connecting()..fail(Unreachable())).password, isNull));
    test('a dropped connection still holds its password, to reconnect with', () => expect(dropped().password, 'hunter2'));

    Glados(any.list(any.intInRange(0, 5))).test('after any sequence of moves, an ended connection holds no password',
        (moves) {
      final connection = connecting();
      for (final move in moves) {
        try {
          [
            connection.open,
            connection.drop,
            connection.close,
            () => connection.reconnect(start),
            () => connection.fail(Unreachable()),
          ][move]();
        } on IllegalTransition {
          continue;
        }
      }
      if (connection.status == ConnectionStatus.closed || connection.status == ConnectionStatus.failed) {
        expect(connection.password, isNull);
      }
    });
  });

  group('ADroppedLinkIsRemadeWithoutAsking', () {
    test('reconnecting starts the thirty seconds again from now', () {
      final later = start.add(const Duration(minutes: 10));
      expect((dropped()..reconnect(later)).tryingSince, later);
    });

    test('a connection that is not dropped is not reconnected', () {
      expect(() => open().reconnect(start), throwsA(isA<IllegalTransition>()));
      expect(open().status, ConnectionStatus.open);
    });
  });

  group('AnAcceptedPasswordOpensTheConnection', () {
    test('an accepted password does not open a connection that is not connecting', () {
      final failed = connecting()..fail(Unreachable());

      expect(() => failed.open(), throwsA(isA<IllegalTransition>()));
      expect(failed.status, ConnectionStatus.failed);
    });
  });

  group('ALostLinkIsDropped', () {
    test('a connection still connecting is not dropped by a lost link', () {
      expect(() => connecting().drop(), throwsA(isA<IllegalTransition>()));
    });
  });

  group('ThePasswordAnswersEitherWayOfAsking', () {
    test('every prompt the host asks while connecting is answered with the password', () {
      expect(connecting().answerPrompts(2), ['hunter2', 'hunter2']);
    });

    test('a connection that is not connecting answers no prompts', () {
      expect(open().answerPrompts(1), isEmpty);
      expect((open()..close()).answerPrompts(1), isEmpty);
    });
  });
}
