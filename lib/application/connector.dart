import '../domain/connection.dart';
import '../domain/host.dart';
import 'key_trust.dart';
import 'ports.dart';

sealed class ConnectOutcome {}

class Connected extends ConnectOutcome {
  Connected(this.connection, this.link);

  final Connection connection;
  SshLink link;
}

class NotConnected extends ConnectOutcome {
  NotConnected(this.connection);

  final Connection connection;
}

class Connector {
  Connector({
    required this.ssh,
    required this.trust,
    required this.clock,
    required this.notices,
    required this.settings,
  }) : _policy = RetryPolicy.of(settings);

  final SshPort ssh;
  final KeyTrust trust;
  final Clock clock;
  final ConnectionNotices notices;
  final ConnectionSettings settings;
  final RetryPolicy _policy;
  final List<Connected> _waitingForTheApp = [];

  bool appInFront = false;
  bool _online = true;

  Future<void> networkChanged(bool online) async {
    _online = online;
    if (online && appInFront) await appResumed();
  }

  Future<ConnectOutcome> connect(Host host, String password) async {
    final connection = Connection(host: host, password: password, startedAt: clock.now());
    final link = await _attempt(connection);
    if (link == null) return NotConnected(connection);
    final outcome = Connected(connection, link);
    notices.connected(host);
    _watch(outcome);
    return outcome;
  }

  Future<void> appResumed() async {
    if (!_online) return;
    final waiting = List.of(_waitingForTheApp);
    _waitingForTheApp.clear();
    for (final outcome in waiting) {
      await _reconnect(outcome);
    }
  }

  void leave(Connected outcome) {
    _waitingForTheApp.remove(outcome);
    if (outcome.connection.status == ConnectionStatus.open || outcome.connection.status == ConnectionStatus.dropped) {
      outcome.connection.close();
    }
    outcome.link.close();
  }

  Future<SshLink?> _attempt(Connection connection, {bool reconnecting = false}) async {
    while (true) {
      try {
        final link = await ssh.connect(
          connection.host,
          connection.password ?? '',
          (key) => trust.check(connection.host, key),
          keepAliveEvery: settings.keepAliveInterval,
          remaining: settings.keepTryingFor - clock.now().difference(connection.tryingSince),
        );
        connection.open();
        return link;
      } on ConnectFailure catch (failure) {
        final step = _policy.after(failure, clock.now().difference(connection.tryingSince));
        if (step case TryAgainIn(:final wait)) {
          if (!reconnecting) notices.cannotReach(connection.host);
          final left = settings.keepTryingFor - clock.now().difference(connection.tryingSince);
          await clock.wait(wait < left ? wait : left);
        } else {
          _giveUp(connection, failure);
          return null;
        }
      }
    }
  }

  void _giveUp(Connection connection, ConnectFailure failure) {
    connection.fail(failure);
    if (failure.isAPasswordRefusal) {
      notices.passwordRefused(connection.host);
    } else {
      notices.gaveUp(connection.host, failure);
    }
  }

  void _watch(Connected outcome) {
    final watched = outcome.link;
    watched.dropped.then((_) => _linkLost(outcome, watched));
  }

  Future<void> _linkLost(Connected outcome, SshLink watched) async {
    if (outcome.link != watched || outcome.connection.status != ConnectionStatus.open) return;
    outcome.connection.drop();
    if (appInFront && _online) {
      await _reconnect(outcome);
    } else {
      if (appInFront) notices.reconnecting(outcome.connection.host);
      _waitingForTheApp.add(outcome);
    }
  }

  Future<void> _reconnect(Connected outcome) async {
    if (outcome.connection.status != ConnectionStatus.dropped) return;
    notices.reconnecting(outcome.connection.host);
    outcome.connection.reconnect(clock.now());
    final link = await _attempt(outcome.connection, reconnecting: true);
    if (link == null) return;
    outcome.link = link;
    _watch(outcome);
    notices.connected(outcome.connection.host);
  }
}
