import 'package:glados/glados.dart';
import 'package:remcode/application/add_session.dart';
import 'package:remcode/domain/folder.dart';
import 'package:remcode/domain/host.dart';
import 'package:remcode/domain/remcode_session.dart';
import 'package:remcode/domain/session_name.dart';
import 'package:remcode/domain/session_shelf.dart';
import 'package:remcode/domain/tmux_listing.dart';

import '../../support/fakes.dart';

HostForm laptopForm() => HostForm(label: 'Laptop', hostname: 'api-laptop', username: 'owner', port: '22');

Host laptop() => (laptopForm().submit() as HostAccepted).host;

void main() {
  late FakeHostStore hosts;
  late FakeSessionStore store;
  late FakePasswordVault vault;
  late FakeUnlocker unlocker;
  late FakeTmuxHost tmux;
  late FakeClock clock;
  late SessionShelf shelf;
  late List<RemcodeSession> opened;

  AddSession adding() => AddSession(
        hosts: hosts,
        store: store,
        shelf: shelf,
        vault: vault,
        unlocker: unlocker,
        linkTo: (host, password) async => FakeSshLink(tmux),
        open: (session) async => opened.add(session),
        clock: clock,
      );

  setUp(() {
    hosts = FakeHostStore();
    store = FakeSessionStore();
    vault = FakePasswordVault();
    unlocker = FakeUnlocker();
    tmux = FakeTmuxHost();
    clock = FakeClock();
    shelf = SessionShelf([]);
    opened = [];
  });

  group('AddingASessionPicksAHost', () {
    test('the hosts already used are offered, with new host after them', () async {
      hosts.saved = [laptop()];

      final choice = await adding().start();

      expect(choice.hosts, [laptop()]);
      expect(choice.offersNewHost, isTrue);
    });

    test('with no hosts yet only new host is offered', () async {
      final choice = await adding().start();

      expect(choice.hosts, isEmpty);
      expect(choice.offersNewHost, isTrue);
    });
  });

  group('NewHostAddsTheHostThenAndThere', () {
    test('a new host is saved as soon as it is given', () async {
      await adding().newHost(laptopForm(), password: 'hunter2');

      expect(hosts.saved.single.hostname, 'api-laptop');
    });
  });

  group('TheFirstPasswordIsTypedOnceAndSavedBehindTheFingerprint', () {
    test('the first password is saved behind the fingerprint once it is scanned', () async {
      await adding().newHost(laptopForm(), password: 'hunter2');

      expect(unlocker.fingerprintAsks, 1);
      expect(vault.locked.values, ['hunter2']);
    });

    test('if the fingerprint is not scanned, the password is not saved', () async {
      unlocker
        ..fingerprintAnswer = false
        ..pinAnswer = false;

      await adding().newHost(laptopForm(), password: 'hunter2');

      expect(vault.locked, isEmpty);
    });

    test('a second session on the same host asks for no password at all', () async {
      await adding().newHost(laptopForm(), password: 'hunter2');
      unlocker.fingerprintAsks = 0;

      final choice = await adding().start();
      await adding().pickHost(choice.hosts.single);

      expect(unlocker.fingerprintAsks, lessThanOrEqualTo(1));
      expect(vault.locked, hasLength(1));
    });
  });

  group('ARefusedSavedPasswordIsReplaced', () {
    test('a new password for a host replaces the saved one behind the fingerprint', () async {
      await vault.lockAway(laptop(), 'old');

      await adding().replacePassword(laptop(), 'new');

      expect(unlocker.fingerprintAsks, 1);
      expect(vault.locked.values, ['new']);
    });

    test('with no saved password there is nothing to replace: it is saved as the first', () async {
      final outcome = await adding().replacePassword(laptop(), 'new');

      expect(outcome, isA<SavedAsFirst>());
      expect(vault.locked.values, ['new']);
    });
  });

  group('PickingAHostShowsItsRunningTmuxSessions', () {
    test('picking a host lists the tmux sessions running there, most recently active first', () async {
      tmux.sessions['old'] = FakeTmuxSession('old', lastActivity: DateTime.utc(2026, 11, 1), attached: 1, windows: 2);
      tmux.sessions['new'] = FakeTmuxSession('new', lastActivity: DateTime.utc(2026, 11, 18));

      final running = await adding().pickHost(laptop()) as RunningSessions;

      expect(running.sessions.map((s) => s.name), ['new', 'old']);
      expect(running.sessions.last.windows, 2);
      expect(running.sessions.last.attachedClients, 1);
    });

    test('a host with no tmux server shows no running sessions and no problem', () async {
      final running = await adding().pickHost(laptop()) as RunningSessions;

      expect(running.sessions, isEmpty);
      expect(running.problem, isNull);
    });
  });

  group('RefreshingReadsThemAgain', () {
    test('refreshing picks up a session started since', () async {
      await adding().pickHost(laptop());
      tmux.sessions['fresh'] = FakeTmuxSession('fresh');

      final again = await adding().pickHost(laptop()) as RunningSessions;

      expect(again.sessions.map((s) => s.name), ['fresh']);
    });
  });

  group('ARunningSessionAlreadyAddedIsMarked', () {
    test('a running session that already has a phone entry is marked', () async {
      tmux.sessions['api'] = FakeTmuxSession('api');
      tmux.sessions['web'] = FakeTmuxSession('web');
      shelf.add(RemcodeSession(
          host: laptop(), name: SessionName('api'), command: 'claude', folder: Folder('~'), added: clock.now(), lastConnected: null));

      final marked = await adding().alreadyAdded(laptop());

      expect(marked, {'api'});
    });
  });

  group('APickedRunningSessionFillsInItsCommandAndFolder', () {
    test('picking a running claude session fills in its name, command and folder', () async {
      tmux.sessions['api'] = FakeTmuxSession('api', program: 'claude', folder: '/home/owner/Code/api');

      final draft = await adding().draftFromRunning(laptop(), 'api');

      expect(draft.name, 'api');
      expect(draft.command, 'claude');
      expect(draft.folder, '/home/owner/Code/api');
    });

    for (final program in ['opencode', 'codex']) {
      test('picking a running $program session keeps its command and folder', () async {
        tmux.sessions['web'] = FakeTmuxSession('web', program: program, folder: '/srv/web');

        final draft = await adding().draftFromRunning(laptop(), 'web');

        expect(draft.command, program);
        expect(draft.folder, '/srv/web');
      });
    }

    for (final shell in ['bash', 'zsh', 'fish', 'sh', '-zsh']) {
      test('a pane at a $shell prompt leaves the command for the owner, offering the usual ones', () async {
        tmux.sessions['api'] = FakeTmuxSession('api', program: shell);

        final draft = await adding().draftFromRunning(laptop(), 'api');

        expect(draft.command, isEmpty);
        expect(draft.commandsOffered, ['claude', 'opencode', 'codex']);
      });
    }
  });

  group('AddingARemcodeSessionSavesAndOpensIt', () {
    test('finishing saves the session at once and opens it', () async {
      await adding().finish(SessionDraft(host: laptop(), name: 'api', command: 'claude', folder: '~/Code/api'));

      expect(store.saved.single.name.text, 'api');
      expect(store.saved.single.added, clock.now());
      expect(store.saved.single.lastConnected, isNull);
      expect(opened.single.name.text, 'api');
    });

    for (final (name, command, folder) in [('', 'claude', '~'), ('api', '', '~'), ('api', 'claude', '')]) {
      test('an empty name, command or folder is not saved ("$name", "$command", "$folder")', () async {
        final outcome =
            await adding().finish(SessionDraft(host: laptop(), name: name, command: command, folder: folder));

        expect(outcome, isA<SomethingMissing>());
        expect(store.saved, isEmpty);
        expect(opened, isEmpty);
      });
    }

    test('a name tmux cannot take is refused', () async {
      final outcome =
          await adding().finish(SessionDraft(host: laptop(), name: 'api.work', command: 'claude', folder: '~'));

      expect(outcome, isA<InvalidName>());
      expect(store.saved, isEmpty);
    });

    test('a name already used on that host is refused', () async {
      await adding().finish(SessionDraft(host: laptop(), name: 'api', command: 'claude', folder: '~'));

      final outcome =
          await adding().finish(SessionDraft(host: laptop(), name: 'api', command: 'opencode', folder: '~'));

      expect(outcome, isA<NameTaken>());
      expect(store.saved, hasLength(1));
    });

    Glados(any.letterOrDigits).test('whatever is typed, nothing is saved without a valid name', (name) async {
      store.saved = [];
      shelf = SessionShelf([]);
      await adding().finish(SessionDraft(host: laptop(), name: name, command: 'claude', folder: '~'));

      expect(store.saved.isEmpty, name.isEmpty);
    });
  });
}
