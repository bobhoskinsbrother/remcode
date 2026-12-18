import '../domain/connection.dart';
import '../domain/host.dart';
import '../domain/host_key.dart';
import '../domain/remcode_session.dart';
import '../domain/terminal_size.dart';
import '../domain/text_size.dart';
import '../domain/tmux_command.dart';

abstract interface class Clock {
  DateTime now();

  Future<void> wait(Duration duration);
}

abstract interface class HostStore {
  Future<List<Host>> load();

  Future<void> save(List<Host> hosts);
}

abstract interface class SessionStore {
  Future<List<RemcodeSession>> load();

  Future<void> save(List<RemcodeSession> sessions);
}

abstract interface class TrustedKeyStore {
  Future<HostKey?> keyFor(Host host);

  Future<void> trust(Host host, HostKey key);

  Future<void> forget(Host host);
}

abstract interface class KeyChangeLog {
  Future<void> record(KeyChange change);
}

abstract interface class KeyQuestion {
  Future<bool> warnHostChanged(Host host);

  Future<bool> confirmTrustingNewKey(Host host);
}

abstract interface class PasswordVault {
  bool get holdsAnyPassword;

  Future<bool> holdsPasswordFor(Host host);

  Future<void> lockAway(Host host, String password);

  Future<String?> release(Host host);

  Future<void> forget(Host host);
}

abstract interface class Unlocker {
  bool get fingerprintEnrolled;

  Duration? get sinceUnlock;

  Future<bool> askForFingerprint();

  Future<bool> askForPin();
}

abstract interface class PreviousExit {
  bool get closedByAndroidMidSession;
}

abstract interface class ScreenAwake {
  void keepOn();

  void release();
}

abstract interface class PhoneClipboard {
  Future<void> copy(String text);

  Future<String> paste();
}

abstract interface class TextSizeStore {
  Future<TextSize?> load();

  Future<void> save(TextSize size);
}

abstract interface class PtyChannel {
  Stream<List<int>> get output;

  void write(String text);

  void resize(TerminalSize to);

  void close();

  Future<void> get closed;
}

abstract interface class SshLink {
  Future<CommandResult> run(TmuxCommand command);

  Future<PtyChannel> openPty(TmuxCommand attach, TerminalSize size);

  Future<void> get dropped;

  bool get isUp;

  void close();
}

typedef HostKeyCheck = Future<bool> Function(HostKey key);

abstract interface class SshPort {
  Future<SshLink> connect(Host host, String password, HostKeyCheck check, {required Duration keepAliveEvery, required Duration remaining});
}

abstract interface class ConnectionNotices {
  void cannotReach(Host host);

  void gaveUp(Host host, ConnectFailure failure);

  void reconnecting(Host host);

  void connected(Host host);

  void passwordRefused(Host host);

  void tell(String message);
}
