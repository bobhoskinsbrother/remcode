import 'host.dart';

class ConnectionSettings {
  const ConnectionSettings({
    required this.connectTimeout,
    required this.handshakeTimeout,
    required this.keepAliveInterval,
    required this.tryAgainEvery,
    required this.keepTryingFor,
    required this.unlockStandsInFor,
  });

  const ConnectionSettings.standard()
      : connectTimeout = const Duration(seconds: 15),
        handshakeTimeout = const Duration(seconds: 20),
        keepAliveInterval = const Duration(seconds: 15),
        tryAgainEvery = const Duration(seconds: 3),
        keepTryingFor = const Duration(seconds: 30),
        unlockStandsInFor = const Duration(minutes: 5);

  final Duration connectTimeout;
  final Duration handshakeTimeout;
  final Duration keepAliveInterval;
  final Duration tryAgainEvery;
  final Duration keepTryingFor;
  final Duration unlockStandsInFor;
}

sealed class ConnectFailure implements Exception {
  bool get isWorthTryingAgain;

  bool get isAPasswordRefusal => false;

  @override
  bool operator ==(Object other) => other.runtimeType == runtimeType;

  @override
  int get hashCode => runtimeType.hashCode;
}

class Unreachable extends ConnectFailure {
  @override
  bool get isWorthTryingAgain => true;
}

class TimedOut extends ConnectFailure {
  @override
  bool get isWorthTryingAgain => true;
}

class KeyRejected extends ConnectFailure {
  @override
  bool get isWorthTryingAgain => false;
}

class WrongPassword extends ConnectFailure {
  @override
  bool get isWorthTryingAgain => false;

  @override
  bool get isAPasswordRefusal => true;
}

enum ConnectionStatus { connecting, open, dropped, closed, failed }

class IllegalTransition implements Exception {
  IllegalTransition(this.from, this.to);

  final ConnectionStatus from;
  final ConnectionStatus to;

  @override
  String toString() => 'IllegalTransition(${from.name} -> ${to.name})';
}

class Connection {
  Connection({required this.host, required String password, required DateTime startedAt})
      : _password = password,
        _tryingSince = startedAt;

  static const _edges = {
    (ConnectionStatus.connecting, ConnectionStatus.open),
    (ConnectionStatus.connecting, ConnectionStatus.failed),
    (ConnectionStatus.open, ConnectionStatus.dropped),
    (ConnectionStatus.open, ConnectionStatus.closed),
    (ConnectionStatus.dropped, ConnectionStatus.connecting),
    (ConnectionStatus.dropped, ConnectionStatus.closed),
  };

  final Host host;
  String? _password;
  DateTime _tryingSince;
  ConnectionStatus _status = ConnectionStatus.connecting;
  ConnectFailure? _failure;

  ConnectionStatus get status => _status;

  String? get password => _password;

  DateTime get tryingSince => _tryingSince;

  ConnectFailure? get failure => _failure;

  void open() => _move(ConnectionStatus.open);

  void drop() => _move(ConnectionStatus.dropped);

  void fail(ConnectFailure failure) {
    _move(ConnectionStatus.failed);
    _failure = failure;
    _password = null;
  }

  void close() {
    _move(ConnectionStatus.closed);
    _password = null;
  }

  void reconnect(DateTime at) {
    _move(ConnectionStatus.connecting);
    _tryingSince = at;
  }

  List<String> answerPrompts(int count) {
    final held = _password;
    return _status == ConnectionStatus.connecting && held != null ? List.filled(count, held) : const [];
  }

  void _move(ConnectionStatus to) {
    if (!_edges.contains((_status, to))) throw IllegalTransition(_status, to);
    _status = to;
  }
}

sealed class RetryStep {}

class TryAgainIn extends RetryStep {
  TryAgainIn(this.wait);

  final Duration wait;
}

class GiveUp extends RetryStep {}

class RetryPolicy {
  RetryPolicy.of(ConnectionSettings settings)
      : tryAgainEvery = settings.tryAgainEvery,
        keepTryingFor = settings.keepTryingFor;

  final Duration tryAgainEvery;
  final Duration keepTryingFor;

  RetryStep after(ConnectFailure failure, Duration elapsed) =>
      failure.isWorthTryingAgain && elapsed < keepTryingFor ? TryAgainIn(tryAgainEvery) : GiveUp();
}
