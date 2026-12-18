import 'package:material_ui/material_ui.dart';

import '../../application/add_session.dart';
import '../../application/connector.dart';
import '../../application/key_trust.dart';
import '../../application/ports.dart';
import '../../application/session_actions.dart';
import '../../domain/connection.dart';
import '../../domain/host.dart';
import '../../domain/remcode_session.dart';
import '../../domain/session_shelf.dart';
import '../../domain/terminal_size.dart';
import '../../domain/tmux_command.dart';
import '../platform/platform_ports.dart';
import 'dialogs.dart';

class Services {
  Services({
    required this.hosts,
    required this.sessions,
    required this.keys,
    required this.keyLog,
    required this.vault,
    required this.unlocker,
    required this.previousExit,
    required this.exits,
    required this.clock,
    required this.screen,
    required this.clipboard,
    required this.sizes,
    required this.ssh,
    required this.settings,
    required this.shelf,
  });

  final HostStore hosts;
  final SessionStore sessions;
  final TrustedKeyStore keys;
  final KeyChangeLog keyLog;
  final PasswordVault vault;
  final Unlocker unlocker;
  final PreviousExit previousExit;
  final ExitReading exits;
  final Clock clock;
  final ScreenAwake screen;
  final PhoneClipboard clipboard;
  final TextSizeStore sizes;
  final SshPort ssh;
  final ConnectionSettings settings;
  final SessionShelf shelf;

  final GlobalKey<NavigatorState> navigator = GlobalKey<NavigatorState>();
  final GlobalKey<ScaffoldMessengerState> messenger = GlobalKey<ScaffoldMessengerState>();
  final ScreenNotices notices = ScreenNotices();
  final Map<String, Connected> _links = {};
  final Map<String, Future<ConnectOutcome>> _connecting = {};

  late final KeyTrust trust = KeyTrust(store: keys, log: keyLog, question: DialogKeyQuestion(navigator), clock: clock);

  late final Connector connector = Connector(ssh: ssh, trust: trust, clock: clock, notices: notices, settings: settings);

  late final SessionActions actions = SessionActions(
    shelf: shelf,
    store: sessions,
    hosts: hosts,
    confirmer: DialogEndConfirmer(navigator),
    linkTo: (host) async => (await linkFor(host)) ?? (throw StateError('cannot reach ${host.displayName}')),
  );

  AddSession adding(Future<void> Function(RemcodeSession session) open) => AddSession(
        hosts: hosts,
        store: sessions,
        shelf: shelf,
        vault: vault,
        unlocker: unlocker,
        linkTo: (host, password) async => (await connect(host, password)).linkOrFail,
        open: open,
        clock: clock,
      );

  Future<ConnectOutcome> connect(Host host, String password) async {
    final held = _links[host.addressKey];
    if (held != null && held.connection.status == ConnectionStatus.open && held.link.isUp) return held;
    final pending = _connecting[host.addressKey];
    if (pending != null) return pending;
    final attempt = connector.connect(host, password);
    _connecting[host.addressKey] = attempt;
    try {
      final outcome = await attempt;
      if (outcome is Connected) {
        if (_connecting[host.addressKey] == attempt) {
          _links[host.addressKey] = outcome;
        } else {
          connector.leave(outcome);
        }
      }
      return outcome;
    } finally {
      if (_connecting[host.addressKey] == attempt) _connecting.remove(host.addressKey);
    }
  }

  Future<SshLinkHolder?> linkFor(Host host) async {
    final password = await vault.release(host);
    if (password == null) return null;
    final outcome = await connect(host, password);
    return outcome is Connected ? SshLinkHolder(outcome) : null;
  }

  void networkChanged(bool online) {
    connector.networkChanged(online);
    if (!online) {
      for (final held in _links.values) {
        held.link.close();
      }
    }
  }

  void forgetLink(Host host) {
    _connecting.remove(host.addressKey);
    final held = _links.remove(host.addressKey);
    if (held != null) connector.leave(held);
  }
}

class SshLinkHolder implements SshLink {
  SshLinkHolder(this.outcome);

  final Connected outcome;

  SshLink get _link => outcome.link;

  @override
  Future<void> get dropped => _link.dropped;

  @override
  bool get isUp => _link.isUp;

  @override
  void close() {}

  @override
  Future<PtyChannel> openPty(TmuxCommand attach, TerminalSize size) => _link.openPty(attach, size);

  @override
  Future<CommandResult> run(TmuxCommand command) => _link.run(command);
}

extension ConnectOutcomeLink on ConnectOutcome {
  SshLink get linkOrFail => switch (this) {
        Connected(:final link) => link,
        NotConnected(:final connection) => throw connection.failure ?? StateError('not connected'),
      };
}
