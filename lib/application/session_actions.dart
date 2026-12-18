import '../domain/folder.dart';
import '../domain/host.dart';
import '../domain/owner_confirmation.dart';
import '../domain/remcode_session.dart';
import '../domain/session_name.dart';
import '../domain/session_shelf.dart';
import '../domain/tmux_command.dart';
import 'ports.dart';

abstract interface class EndConfirmer {
  Future<bool> confirmEnding(List<RemcodeSession> sessions);
}

class SessionActions {
  SessionActions({
    required this.shelf,
    required this.store,
    required this.hosts,
    required this.confirmer,
    required this.linkTo,
  });

  final SessionShelf shelf;
  final SessionStore store;
  final HostStore hosts;
  final EndConfirmer confirmer;
  final Future<SshLink> Function(Host host) linkTo;

  Future<ShelfOutcome> edit(RemcodeSession session, {required SessionName name, required String command, required Folder folder}) async {
    final outcome = shelf.edit(session, name: name, command: command, folder: folder);
    await store.save(shelf.ordered);
    return outcome;
  }

  Future<void> delete(RemcodeSession session, {required bool endItToo}) async {
    if (endItToo && !await _endConfirmed([session])) return;
    shelf.delete(session);
    await store.save(shelf.ordered);
  }

  Future<bool> end(RemcodeSession session) => _endConfirmed([session]);

  Future<void> deleteHost(Host host, {required bool endThemToo}) async {
    final sessions = shelf.on(host);
    if (endThemToo && sessions.isNotEmpty && !await _endConfirmed(sessions)) return;
    shelf.deleteOn(host);
    await store.save(shelf.ordered);
    final remaining = (await hosts.load()).where((h) => !h.isAtSameAddressAs(host)).toList();
    await hosts.save(remaining);
  }

  Future<bool> _endConfirmed(List<RemcodeSession> sessions) async {
    if (!await confirmer.confirmEnding(sessions)) return false;
    for (final session in sessions) {
      final link = await linkTo(session.host);
      final result = await link.run(EndSession(session.name, OwnerConfirmation.given(session.name)));
      if (!result.succeeded) return false;
    }
    return true;
  }
}
