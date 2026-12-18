import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';

import '../../application/ports.dart';
import '../../domain/connection.dart';
import '../../domain/host.dart';
import '../../domain/host_key.dart';
import '../../domain/terminal_size.dart';
import '../../domain/tmux_command.dart';

class DartsshPort implements SshPort {
  DartsshPort({required this.settings});

  final ConnectionSettings settings;

  @override
  Future<SshLink> connect(Host host, String password, HostKeyCheck check,
      {required Duration keepAliveEvery, required Duration remaining}) async {
    if (remaining <= Duration.zero) throw TimedOut();
    final elapsed = Stopwatch()..start();
    final socket = await _open(host, remaining);
    var keyRefused = false;
    final client = SSHClient(
      socket,
      username: host.username,
      onPasswordRequest: () => password,
      onUserInfoRequest: (request) => List.filled(request.prompts.length, password),
      onVerifyHostKey: (type, fingerprint) async {
        final accepted = await check(HostKey(type, utf8.decode(fingerprint)));
        keyRefused = !accepted;
        return accepted;
      },
      keepAliveInterval: keepAliveEvery,
      handshakeTimeout: settings.handshakeTimeout,
      authTimeout: settings.handshakeTimeout,
    );
    try {
      await client.authenticated.timeout(remaining - elapsed.elapsed);
    } on Object catch (error) {
      client.close();
      throw keyRefused ? KeyRejected() : FailureReading(error).failure;
    }
    return DartsshLink(client);
  }

  Future<SSHSocket> _open(Host host, Duration remaining) async {
    try {
      final timeout = remaining < settings.connectTimeout ? remaining : settings.connectTimeout;
      return await SSHSocket.connect(host.hostname, host.port.number, timeout: timeout);
    } on Object catch (error) {
      throw FailureReading(error).failure;
    }
  }
}

class FailureReading {
  FailureReading(this.error);

  final Object error;

  ConnectFailure get failure => <(bool, ConnectFailure Function())>[
        (error is SSHAuthFailError, WrongPassword.new),
        (_handshakeTimedOut, TimedOut.new),
        (error is SSHHostkeyError, KeyRejected.new),
        (error is TimeoutException || '$error'.toLowerCase().contains('timed out') || '$error'.contains('timeout'), TimedOut.new),
        (true, Unreachable.new),
      ].firstWhere((reading) => reading.$1).$2();

  bool get _handshakeTimedOut {
    final failure = error;
    return failure is SSHAuthAbortError && failure.reason is SSHHandshakeError &&
        failure.reason.toString().toLowerCase().contains('timed out');
  }
}

class DartsshLink implements SshLink {
  DartsshLink(this.client);

  final SSHClient client;

  @override
  Future<CommandResult> run(TmuxCommand command) async {
    final result = await client.runWithResult(command.line);
    return CommandResult(
      exitCode: result.exitCode ?? -1,
      stdout: utf8.decode(result.stdout, allowMalformed: true),
      stderr: utf8.decode(result.stderr, allowMalformed: true),
    );
  }

  @override
  Future<PtyChannel> openPty(TmuxCommand attach, TerminalSize size) async {
    final session = await client.execute(
      attach.line,
      pty: SSHPtyConfig(type: 'xterm-256color', width: size.columns, height: size.rows),
    );
    return DartsshPty(session);
  }

  @override
  Future<void> get dropped => client.done.catchError((Object _) {});

  @override
  bool get isUp => !client.isClosed;

  @override
  void close() => client.close();
}

class DartsshPty implements PtyChannel {
  DartsshPty(this.session) : output = session.stdout.cast<List<int>>().asBroadcastStream();

  final SSHSession session;

  @override
  final Stream<List<int>> output;

  @override
  void write(String text) => session.write(Uint8List.fromList(utf8.encode(text)));

  @override
  void resize(TerminalSize to) => session.resizeTerminal(to.columns, to.rows);

  @override
  void close() => session.channel.destroy();

  @override
  Future<void> get closed => session.done.catchError((Object _) {});
}
