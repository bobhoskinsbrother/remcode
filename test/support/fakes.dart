import 'dart:async';
import 'dart:convert';

import 'package:remcode/application/ports.dart';
import 'package:remcode/domain/connection.dart';
import 'package:remcode/domain/folder.dart';
import 'package:remcode/domain/host.dart';
import 'package:remcode/domain/host_key.dart';
import 'package:remcode/domain/remcode_session.dart';
import 'package:remcode/domain/terminal_size.dart';
import 'package:remcode/domain/tmux_command.dart';

class FakeClock implements Clock {
  FakeClock([DateTime? start]) : _now = start ?? DateTime.utc(2026, 11, 18, 9);

  DateTime _now;

  @override
  DateTime now() => _now;

  void advance(Duration by) => _now = _now.add(by);

  final List<Duration> waits = [];

  @override
  Future<void> wait(Duration duration) async {
    waits.add(duration);
    advance(duration);
  }
}

class FakeNotices implements ConnectionNotices {
  final List<String> said = [];

  @override
  void cannotReach(Host host) => said.add('cannot reach ${host.displayName}');

  @override
  void gaveUp(Host host, ConnectFailure failure) => said.add('gave up on ${host.displayName}: ${failure.runtimeType}');

  @override
  void reconnecting(Host host) => said.add('reconnecting ${host.displayName}');

  @override
  void connected(Host host) => said.add('connected ${host.displayName}');

  @override
  void passwordRefused(Host host) => said.add('password refused by ${host.displayName}');

  @override
  void tell(String message) => said.add(message);
}

class FakePreviousExit implements PreviousExit {
  FakePreviousExit({this.closedByAndroidMidSession = false});

  @override
  bool closedByAndroidMidSession;
}

class FakeHostStore implements HostStore {
  List<Host> saved = [];

  @override
  Future<List<Host>> load() async => List.of(saved);

  @override
  Future<void> save(List<Host> hosts) async => saved = List.of(hosts);
}

class FakeSessionStore implements SessionStore {
  List<RemcodeSession> saved = [];

  @override
  Future<List<RemcodeSession>> load() async => List.of(saved);

  @override
  Future<void> save(List<RemcodeSession> sessions) async =>
      saved = List.of(sessions);
}

class FakeTrustedKeyStore implements TrustedKeyStore {
  final Map<String, HostKey> keys = {};

  @override
  Future<HostKey?> keyFor(Host host) async => keys[host.addressKey];

  @override
  Future<void> trust(Host host, HostKey key) async => keys[host.addressKey] = key;

  @override
  Future<void> forget(Host host) async => keys.remove(host.addressKey);
}

class FakeKeyChangeLog implements KeyChangeLog {
  final List<KeyChange> entries = [];

  @override
  Future<void> record(KeyChange change) async => entries.add(change);
}

class FakeKeyQuestion implements KeyQuestion {
  FakeKeyQuestion({this.trustsNewKey = false, this.confirms = false});

  bool trustsNewKey;
  bool confirms;
  final List<Host> warnedAbout = [];
  final List<Host> askedToConfirm = [];

  @override
  Future<bool> warnHostChanged(Host host) async {
    warnedAbout.add(host);
    return trustsNewKey;
  }

  @override
  Future<bool> confirmTrustingNewKey(Host host) async {
    askedToConfirm.add(host);
    return confirms;
  }
}

class FakePasswordVault implements PasswordVault {
  final Map<String, String> locked = {};
  final List<String> released = [];
  bool unlocks = true;

  @override
  bool get holdsAnyPassword => locked.isNotEmpty;

  @override
  Future<bool> holdsPasswordFor(Host host) async =>
      locked.containsKey(host.addressKey);

  @override
  Future<void> lockAway(Host host, String password) async =>
      locked[host.addressKey] = password;

  @override
  Future<String?> release(Host host) async {
    if (!unlocks) return null;
    released.add(host.addressKey);
    return locked[host.addressKey];
  }

  @override
  Future<void> forget(Host host) async => locked.remove(host.addressKey);
}

class FakeUnlocker implements Unlocker {
  FakeUnlocker({
    this.fingerprintEnrolled = true,
    this.fingerprintAnswer = true,
    this.pinAnswer = true,
    this.sinceUnlock,
  });

  @override
  bool fingerprintEnrolled;
  bool fingerprintAnswer;
  bool pinAnswer;
  @override
  Duration? sinceUnlock;
  int fingerprintAsks = 0;
  int pinAsks = 0;

  @override
  Future<bool> askForFingerprint() async {
    fingerprintAsks++;
    return fingerprintAnswer;
  }

  @override
  Future<bool> askForPin() async {
    pinAsks++;
    return pinAnswer;
  }
}

class FakeScreenAwake implements ScreenAwake {
  bool keptOn = false;

  @override
  void keepOn() => keptOn = true;

  @override
  void release() => keptOn = false;
}

class FakeClipboard implements PhoneClipboard {
  String held = '';

  @override
  Future<void> copy(String text) async => held = text;

  @override
  Future<String> paste() async => held;
}

class FakePty implements PtyChannel {
  FakePty(this.size);

  TerminalSize size;
  final StringBuffer received = StringBuffer();
  final List<TerminalSize> resizes = [];
  final StreamController<List<int>> _output = StreamController.broadcast();
  final Completer<void> _closed = Completer();
  bool closedByPhone = false;

  @override
  Stream<List<int>> get output => _output.stream;

  @override
  void write(String text) => received.write(text);

  @override
  void resize(TerminalSize to) {
    size = to;
    resizes.add(to);
  }

  @override
  void close() {
    closedByPhone = true;
    if (!_closed.isCompleted) _closed.complete();
  }

  @override
  Future<void> get closed => _closed.future;

  void emit(String text) => _output.add(utf8.encode(text));

  void emitBytes(List<int> bytes) => _output.add(bytes);

  void hangUp() {
    if (!_closed.isCompleted) _closed.complete();
  }
}

class FakeTmuxHost {
  final Map<String, FakeTmuxSession> sessions = {};
  final Set<String> folders = {'/home/owner', '/home/owner/Code/api'};
  final Set<String> commands = {'claude', 'opencode', 'codex'};
  bool tmuxInstalled = true;
  final List<TmuxCommand> received = [];

  CommandResult answer(TmuxCommand command) {
    received.add(command);
    if (!tmuxInstalled) {
      return CommandResult(exitCode: 127, stdout: '', stderr: 'sh: tmux: not found');
    }
    return switch (command) {
      ListSessions() => _list(),
      FindFolder(:final folder) => folders.contains(folder.expandedFor('/home/owner'))
          ? CommandResult.ok('')
          : CommandResult(exitCode: 1, stdout: '', stderr: 'no such folder'),
      NewDetachedSession(:final name, :final folder) => _create(name.text, folder),
      TypeIntoSession(:final name, :final text) => _type(name.text, text),
      AttachOrCreate(:final name) => _attach(name.text),
      TurnMouseOn(:final name) => _mouse(name.text),
      SizeByLatestClient() => CommandResult.ok(''),
      LeaveHistory() => CommandResult.ok(''),
      ReadHistoryShown() => CommandResult.ok('0'),
      ReadPaneInput(:final name) => CommandResult.ok(sessions[name.text]!.acceptsMouse ? '0 1\n' : '0 0\n'),
      ReadRunningProgram(:final name) => _running(name.text),
      EndSession(:final name) => _end(name.text),
    };
  }

  CommandResult _list() {
    if (sessions.isEmpty) {
      return CommandResult(exitCode: 1, stdout: '', stderr: 'no server running on /tmp/tmux-1000/default');
    }
    final lines = sessions.values.map((s) =>
        '${s.name}\t${s.windows}\t${s.attached}\t${(s.lastActivity?.millisecondsSinceEpoch ?? 0) ~/ 1000}');
    return CommandResult.ok('${lines.join('\n')}\n');
  }

  CommandResult _create(String name, Folder folder) {
    sessions[name] = FakeTmuxSession(name, folder: folder.expandedFor('/home/owner'));
    return CommandResult.ok('');
  }

  CommandResult _type(String name, String text) {
    sessions[name]?.typed.add(text);
    return CommandResult.ok('');
  }

  CommandResult _attach(String name) {
    sessions.putIfAbsent(name, () => FakeTmuxSession(name)).attached++;
    return CommandResult.ok('');
  }

  CommandResult _mouse(String name) {
    sessions[name]?.mouseOn = true;
    return CommandResult.ok('');
  }

  CommandResult _running(String name) {
    final session = sessions[name];
    if (session == null) return CommandResult(exitCode: 1, stdout: '', stderr: "can't find session");
    return CommandResult.ok('${session.program}\t${session.folder}\n');
  }

  CommandResult _end(String name) {
    sessions.remove(name);
    return CommandResult.ok('');
  }
}

class FakeTmuxSession {
  FakeTmuxSession(this.name, {this.windows = 1, this.attached = 0, this.lastActivity, this.program = 'zsh', this.folder = '/home/owner'});

  final String name;
  int windows;
  int attached;
  DateTime? lastActivity;
  String program;
  String folder;
  bool mouseOn = false;
  bool acceptsMouse = false;
  final List<String> typed = [];
}

class FakeSshLink implements SshLink {
  FakeSshLink(this.host);

  final FakeTmuxHost host;
  final List<FakePty> ptys = [];
  final Completer<void> _dropped = Completer();
  bool closed = false;

  @override
  Future<CommandResult> run(TmuxCommand command) async => host.answer(command);

  @override
  Future<PtyChannel> openPty(TmuxCommand attach, TerminalSize size) async {
    host.answer(attach);
    final pty = FakePty(size);
    ptys.add(pty);
    return pty;
  }

  @override
  Future<void> get dropped => _dropped.future;

  @override
  bool get isUp => !_dropped.isCompleted && !closed;

  @override
  void close() => closed = true;

  void drop() {
    if (!_dropped.isCompleted) _dropped.complete();
    for (final pty in ptys) {
      pty.hangUp();
    }
  }
}

class FakeSshPort implements SshPort {
  FakeSshPort({FakeTmuxHost? host}) : tmux = host ?? FakeTmuxHost();

  final FakeTmuxHost tmux;
  HostKey presentedKey = HostKey('ssh-ed25519', 'SHA256:first');
  String acceptedPassword = 'hunter2';
  final List<ConnectFailure> failuresToGive = [];
  final List<String> passwordsSent = [];
  final List<FakeSshLink> links = [];
  int attempts = 0;
  final List<Duration> keepAlivesAskedFor = [];
  final List<Duration> budgets = [];

  @override
  Future<SshLink> connect(Host host, String password, HostKeyCheck check, {required Duration keepAliveEvery, required Duration remaining}) async {
    budgets.add(remaining);
    attempts++;
    keepAlivesAskedFor.add(keepAliveEvery);
    if (failuresToGive.isNotEmpty) throw failuresToGive.removeAt(0);
    final accepted = await check(presentedKey);
    if (!accepted) throw KeyRejected();
    passwordsSent.add(password);
    if (password != acceptedPassword) throw WrongPassword();
    final link = FakeSshLink(tmux);
    links.add(link);
    return link;
  }
}
