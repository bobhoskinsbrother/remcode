import 'folder.dart';
import 'host.dart';
import 'remcode_session.dart';
import 'session_name.dart';

sealed class ShelfOutcome {}

class Added extends ShelfOutcome {}

class Edited extends ShelfOutcome {}

class NameTaken extends ShelfOutcome {}

class SomethingMissing extends ShelfOutcome {}

class InvalidName extends ShelfOutcome {}

class SessionShelf {
  SessionShelf(List<RemcodeSession> sessions) : _sessions = List.of(sessions);

  static const commandsOffered = ['claude', 'opencode', 'codex'];

  final List<RemcodeSession> _sessions;

  List<RemcodeSession> get ordered => List.of(_sessions)..sort(_mostRecentFirst);

  RemcodeSession? get mostRecentlyConnected => ordered.where((s) => !s.hasNeverConnected).firstOrNull;

  bool get isEmpty => _sessions.isEmpty;

  List<RemcodeSession> on(Host host) => ordered.where((s) => s.host.isAtSameAddressAs(host)).toList();

  ShelfOutcome add(RemcodeSession session) {
    final problem = _problemWith(session, ignoring: null);
    if (problem != null) return problem;
    _sessions.add(session);
    return Added();
  }

  ShelfOutcome edit(RemcodeSession session, {required SessionName name, required String command, required Folder folder}) {
    final index = _indexOf(session);
    final edited = _sessions[index].edited(name: name, command: command.trim(), folder: folder);
    final problem = _problemWith(edited, ignoring: _sessions[index]);
    if (problem != null) return problem;
    _sessions[index] = edited;
    return Edited();
  }

  void connected(RemcodeSession session, DateTime at) {
    final index = _indexOf(session);
    _sessions[index] = _sessions[index].connectedAt(at);
  }

  void delete(RemcodeSession session) => _sessions.removeWhere((s) => s.isSameSessionAs(session));

  void deleteOn(Host host) => _sessions.removeWhere((s) => s.host.isAtSameAddressAs(host));

  int _indexOf(RemcodeSession session) => _sessions.indexWhere((s) => s.isSameSessionAs(session));

  ShelfOutcome? _problemWith(RemcodeSession session, {required RemcodeSession? ignoring}) {
    final taken = _sessions.any((s) => s.isSameSessionAs(session) && (ignoring == null || !s.isSameSessionAs(ignoring)));
    final checks = <(bool, ShelfOutcome Function())>[
      (session.name.isEmpty || session.command.trim().isEmpty || session.folder.isEmpty, SomethingMissing.new),
      (!session.name.isValid, InvalidName.new),
      (taken, NameTaken.new),
    ];
    return checks.where((check) => check.$1).firstOrNull?.$2();
  }

  int _mostRecentFirst(RemcodeSession a, RemcodeSession b) {
    final byConnection = _compareNewestFirst(a.lastConnected, b.lastConnected);
    return byConnection != 0 ? byConnection : b.added.compareTo(a.added);
  }

  int _compareNewestFirst(DateTime? a, DateTime? b) => a == null || b == null
      ? (a == null ? 1 : 0) - (b == null ? 1 : 0)
      : b.compareTo(a);
}
