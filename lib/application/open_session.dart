import 'dart:async';

import '../domain/attachment.dart';
import '../domain/remcode_session.dart';
import '../domain/session_shelf.dart';
import '../domain/terminal_size.dart';
import '../domain/tmux_command.dart';
import '../domain/tmux_listing.dart';
import 'ports.dart';

sealed class SessionOpening {}

class Opened extends SessionOpening {
  Opened(this.session, this.attachment, this.pty);

  final RemcodeSession session;
  final Attachment attachment;
  final PtyChannel pty;
}

class FolderNotFound extends SessionOpening {
  FolderNotFound(this.session);

  final RemcodeSession session;
}

class NoTmux extends SessionOpening {
  NoTmux(this.problem);

  final String problem;
}

class LinkDown extends SessionOpening {}

class OpenSession {
  OpenSession({
    required this.link,
    required this.shelf,
    required this.store,
    required this.hosts,
    required this.notices,
    required this.clock,
  });

  final SshLink link;
  final SessionShelf shelf;
  final SessionStore store;
  final HostStore hosts;
  final ConnectionNotices notices;
  final Clock clock;

  Future<SessionOpening> open(RemcodeSession session, TerminalSize size) async {
    if (!link.isUp) return LinkDown();
    final listing = TmuxListing.read(await link.run(ListSessions()), hostName: session.host.displayName);
    if (listing is! RunningSessions) {
      notices.tell(listing.problem ?? '');
      return NoTmux(listing.problem ?? '');
    }
    if (!listing.names.contains(session.name.text)) {
      final setUp = await _setUp(session);
      if (setUp != null) return setUp;
    }
    await link.run(TurnMouseOn(session.name));
    await link.run(SizeByLatestClient(session.name));
    return _attach(session, size);
  }

  void detach(Opened opened) {
    opened.pty.close();
    if (opened.attachment.isLive) opened.attachment.detach();
  }

  Future<SessionOpening?> _setUp(RemcodeSession session) async {
    final found = await link.run(FindFolder(session.folder));
    if (!found.succeeded) {
      notices.tell('${session.folder.text} was not found on ${session.host.displayName}');
      return FolderNotFound(session);
    }
    await link.run(NewDetachedSession(session.name, session.folder));
    if (session.command.trim().isNotEmpty) await link.run(TypeIntoSession(session.name, session.command.trim()));
    return null;
  }

  Future<SessionOpening> _attach(RemcodeSession session, TerminalSize size) async {
    final pty = await link.openPty(AttachOrCreate(session.name), size);
    final attachment = Attachment(sessionName: session.name, size: size);
    late final StreamSubscription<List<int>> firstScreen;
    firstScreen = pty.output.listen((_) {
      firstScreen.cancel();
      attachment.screenDrawn();
      shelf.connected(session, clock.now());
      store.save(shelf.ordered);
    });
    pty.closed.then((_) => attachment.ptyLost());
    return Opened(session, attachment, pty);
  }
}
