import '../domain/folder.dart';
import '../domain/host.dart';
import '../domain/remcode_session.dart';
import '../domain/session_name.dart';
import '../domain/session_shelf.dart';
import '../domain/tmux_command.dart';
import '../domain/tmux_listing.dart';
import 'ports.dart';

class HostChoice {
  HostChoice(this.hosts);

  final List<Host> hosts;

  bool get offersNewHost => true;
}

class SessionDraft {
  SessionDraft({required this.host, required this.name, required this.command, required this.folder});

  final Host host;
  final String name;
  final String command;
  final String folder;

  List<String> get commandsOffered => SessionShelf.commandsOffered;
}

sealed class PasswordSaving {}

class Replaced extends PasswordSaving {}

class SavedAsFirst extends PasswordSaving {}

class NotSaved extends PasswordSaving {}

class RunningProgram {
  RunningProgram(String line) : _fields = line.trim().split('\t');

  static const _shells = {'bash', 'zsh', 'fish', 'sh', 'dash', 'ksh', 'tcsh', 'csh', 'ash', 'nu'};

  final List<String> _fields;

  String get _program => _fields.first.replaceFirst(RegExp('^-'), '');

  String get command => _shells.contains(_program) ? '' : _program;

  String get folder => _fields.length > 1 ? _fields[1] : '~';
}

class AddSession {
  AddSession({
    required this.hosts,
    required this.store,
    required this.shelf,
    required this.vault,
    required this.unlocker,
    required this.linkTo,
    required this.open,
    required this.clock,
  });

  final HostStore hosts;
  final SessionStore store;
  final SessionShelf shelf;
  final PasswordVault vault;
  final Unlocker unlocker;
  final Future<SshLink> Function(Host host, String password) linkTo;
  final Future<void> Function(RemcodeSession session) open;
  final Clock clock;

  Future<HostChoice> start() async => HostChoice(await hosts.load());

  Future<Host?> newHost(HostForm form, {required String password}) async {
    final outcome = form.submit();
    if (outcome is! HostAccepted) return null;
    await hosts.save([...await hosts.load(), outcome.host]);
    await _saveBehindFingerprint(outcome.host, password);
    return outcome.host;
  }

  Future<PasswordSaving> replacePassword(Host host, String password) async {
    final had = await vault.holdsPasswordFor(host);
    final saved = await _saveBehindFingerprint(host, password);
    return !saved
        ? NotSaved()
        : had
            ? Replaced()
            : SavedAsFirst();
  }

  Future<TmuxListing> pickHost(Host host) async {
    final link = await _linkTo(host);
    return TmuxListing.read(await link.run(ListSessions()), hostName: host.displayName);
  }

  Future<Set<String>> alreadyAdded(Host host) async {
    final listing = await pickHost(host);
    final running = listing is RunningSessions ? listing.names : <String>{};
    return shelf.on(host).map((s) => s.name.text).where(running.contains).toSet();
  }

  Future<SessionDraft> draftFromRunning(Host host, String name) async {
    final link = await _linkTo(host);
    final program = RunningProgram((await link.run(ReadRunningProgram(SessionName(name)))).stdout);
    return SessionDraft(host: host, name: name, command: program.command, folder: program.folder);
  }

  Future<ShelfOutcome> finish(SessionDraft draft) async {
    final session = RemcodeSession(
      host: draft.host,
      name: SessionName(draft.name),
      command: draft.command.trim(),
      folder: Folder(draft.folder),
      added: clock.now(),
      lastConnected: null,
    );
    final outcome = shelf.add(session);
    if (outcome is! Added) return outcome;
    await store.save(shelf.ordered);
    await open(session);
    return outcome;
  }

  Future<SshLink> _linkTo(Host host) async => linkTo(host, await vault.release(host) ?? '');

  Future<bool> _saveBehindFingerprint(Host host, String password) async {
    final unlocked = (unlocker.fingerprintEnrolled && await unlocker.askForFingerprint()) || await unlocker.askForPin();
    if (unlocked) await vault.lockAway(host, password);
    return unlocked;
  }
}
