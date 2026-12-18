import '../domain/remcode_session.dart';
import '../domain/session_shelf.dart';

abstract interface class SwitchActions {
  Future<void> detach(RemcodeSession session);

  Future<void> open(RemcodeSession session);
}

class SessionRow {
  SessionRow({required this.id, required this.name, required this.hostName, required this.command, required this.lastConnected});

  final String id;
  final String name;
  final String hostName;
  final String command;
  final String lastConnected;

  @override
  String toString() => 'SessionRow($name, $hostName, $command, $lastConnected)';
}

class SessionList {
  SessionList({required this.rows});

  final List<SessionRow> rows;

  bool get endsWithAddNew => true;
}

class TimeAgo {
  TimeAgo(this.since);

  final Duration since;

  String get wording => <(bool, String Function())>[
        (since < const Duration(minutes: 1), () => 'just now'),
        (since < const Duration(hours: 1), () => '${since.inMinutes}m ago'),
        (since < const Duration(days: 1), () => '${since.inHours}h ago'),
        (true, () => '${since.inDays}d ago'),
      ].firstWhere((rule) => rule.$1).$2();
}

class SessionSwitcher {
  SessionSwitcher({required this.shelf, required this.actions});

  final SessionShelf shelf;
  final SwitchActions actions;
  Future<void> _lastSwitch = Future.value();

  SessionList list({required DateTime now}) => SessionList(rows: [
        for (final session in shelf.ordered)
          SessionRow(
            id: session.key,
            name: session.name.text,
            hostName: session.host.displayName,
            command: session.command,
            lastConnected: session.lastConnected == null ? 'never' : TimeAgo(now.difference(session.lastConnected!)).wording,
          ),
      ]);

  Future<void> choose({required RemcodeSession current, required RemcodeSession chosen}) {
    if (chosen.isSameSessionAs(current)) return _lastSwitch;
    return _lastSwitch = _lastSwitch.then((_) async {
      await actions.detach(current);
      await actions.open(chosen);
    });
  }
}
