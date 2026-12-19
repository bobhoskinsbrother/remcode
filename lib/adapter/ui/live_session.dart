import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:xterm/xterm.dart';

import '../../application/connector.dart';
import '../../application/open_session.dart';
import '../../application/ports.dart';
import '../../application/terminal_session.dart';
import '../../domain/attachment.dart';
import '../../domain/connection_state.dart' as screen;
import '../../domain/remcode_session.dart';
import '../../domain/terminal_size.dart';
import '../../domain/tmux_command.dart';
import '../../domain/tmux_listing.dart';
import 'services.dart';
import 'terminal_prompt.dart';

enum LivePhase { connecting, live, cannotReach, passwordNeeded, folderMissing, noTmux, ended }

class LiveSession extends ChangeNotifier {
  LiveSession({required this.services, required this.session}) {
    terminal.onResize = (columns, rows, _, _) => laidOut(columns, rows);
  }

  final Services services;
  final RemcodeSession session;
  final Terminal terminal = Terminal(maxLines: 5000);
  late final prompt = TerminalPrompt(terminal);
  final TerminalController controller = TerminalController(suspendPointerInput: true);
  final Completer<void> _firstLayout = Completer<void>();

  LivePhase phase = LivePhase.connecting;
  TerminalSession? terminalSession;
  Connected? _outcome;
  Opened? _opened;
  SshLink? _attachedLink;
  bool _leaving = false;
  bool _attaching = false;
  bool _showedBackToLatest = false;
  String _password = '';

  TerminalSize get _size => TerminalSize(columns: terminal.viewWidth, rows: terminal.viewHeight);

  double get fontSize => terminalSession?.textSize.points ?? 13;

  void laidOut(int columns, int rows) {
    if (!_firstLayout.isCompleted) _firstLayout.complete();
    terminalSession?.laidOut(TerminalSize(columns: columns, rows: rows));
  }

  Future<void> start(String password) async {
    _password = password;
    _set(LivePhase.connecting);
    final outcome = await services.connect(session.host, password);
    if (_leaving) return;
    if (outcome is NotConnected) {
      _set(outcome.connection.failure?.isAPasswordRefusal ?? false ? LivePhase.passwordNeeded : LivePhase.cannotReach);
      return;
    }
    _outcome = outcome as Connected;
    services.notices.addListener(_noticesChanged);
    await _attach();
  }

  Future<void> tryAgain() => start(_password);

  Future<void> _attach() async {
    if (_attaching || _leaving) return;
    _attaching = true;
    await _firstLayout.future.timeout(const Duration(seconds: 2), onTimeout: () {});
    if (_leaving) return;
    final link = _outcome!.link;
    final opening = OpenSession(
      link: link,
      shelf: services.shelf,
      store: services.sessions,
      hosts: services.hosts,
      notices: services.notices,
      clock: services.clock,
    );
    late final SessionOpening result;
    try {
      result = await opening.open(session, _size);
    } on Object {
      if (!_leaving && link.isUp) _set(LivePhase.cannotReach);
      return;
    } finally {
      _attaching = false;
    }
    if (_leaving) {
      if (result is Opened) result.pty.close();
      return;
    }
    if (result is! Opened) {
      _set(<(bool, LivePhase)>[
        (result is FolderNotFound, LivePhase.folderMissing),
        (result is NoTmux, LivePhase.noTmux),
        (true, LivePhase.cannotReach),
      ].firstWhere((r) => r.$1).$2);
      return;
    }
    _opened = result;
    _attachedLink = link;
    terminalSession?.left();
    final started = TerminalSession(
      pty: result.pty,
      link: _outcome!.link,
      name: session.name,
      clipboard: services.clipboard,
      clock: services.clock,
      screen: services.screen,
      sizes: services.sizes,
      draw: _drawn,
      onInput: prompt.typed,
      size: _size,
    );
    await started.ready;
    terminalSession = started;
    terminal.onOutput = (text) {
      final held = started.ctrlHeld;
      started.typed(text);
      if (held) notifyListeners();
    };
    started.laidOut(_size);
    await services.exits.enteredSession();
    _set(LivePhase.live);
    final opened = result;
    opened.pty.closed.then((_) => _ptyClosed(opened));
  }

  void _drawn(String text) {
    terminal.write(text);
    final shows = terminalSession?.showsBackToLatest ?? false;
    if (shows != _showedBackToLatest) {
      _showedBackToLatest = shows;
      notifyListeners();
    }
  }

  Future<void> _ptyClosed(Opened closed) async {
    if (_leaving || closed != _opened) return;
    final link = _attachedLink;
    if (link == null || !link.isUp) return;
    late final CommandResult result;
    try {
      result = await link.run(ListSessions());
    } on Object {
      if (_leaving || !link.isUp) return;
      rethrow;
    }
    if (_leaving || closed != _opened) return;
    final listing = TmuxListing.read(result, hostName: session.host.displayName);
    final stillThere = listing is RunningSessions && listing.names.contains(session.name.text);
    if (closed.attachment.status == AttachmentStatus.attached) {
      closed.attachment.clientExited(sessionStillExists: stillThere);
    }
    services.notices.tell(stillThere ? '${session.name} detached' : '${session.name} ended on ${session.host.displayName}');
    _set(LivePhase.ended);
  }

  void _noticesChanged() {
    final opened = _opened;
    final reconnected = services.notices.state is screen.Connected &&
        opened != null &&
        _outcome?.link != _attachedLink &&
        opened.attachment.sessionIsStillRunning;
    if (reconnected) _attach();
    notifyListeners();
  }

  Future<void> checkHistory() async {
    final link = _outcome?.link;
    final session = terminalSession;
    if (link == null || session == null || !link.isUp) return;
    final shown = await link.run(ReadHistoryShown(this.session.name));
    session.historyShown(shown.stdout.trim() == '1');
    notifyListeners();
  }

  Future<void> pinched(double scale) async {
    await terminalSession?.pinched(scale);
    notifyListeners();
  }

  void redraw() => notifyListeners();

  Future<void> detach() async {
    if (_leaving) return;
    _leaving = true;
    services.notices.removeListener(_noticesChanged);
    final opened = _opened;
    if (opened != null) {
      opened.pty.close();
      if (opened.attachment.isLive) opened.attachment.detach();
    }
    terminalSession?.left();
    services.forgetLink(session.host);
    await services.exits.leftSession();
  }

  void _set(LivePhase next) {
    phase = next;
    notifyListeners();
  }
}
