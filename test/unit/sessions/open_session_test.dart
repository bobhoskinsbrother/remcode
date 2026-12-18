import 'package:glados/glados.dart';
import 'package:remcode/application/open_session.dart';
import 'package:remcode/domain/attachment.dart';
import 'package:remcode/domain/folder.dart';
import 'package:remcode/domain/host.dart';
import 'package:remcode/domain/remcode_session.dart';
import 'package:remcode/domain/session_name.dart';
import 'package:remcode/domain/session_shelf.dart';
import 'package:remcode/domain/terminal_size.dart';
import 'package:remcode/domain/tmux_command.dart';

import '../../support/fakes.dart';

Host laptop() =>
    (HostForm(label: 'Laptop', hostname: 'api-laptop', username: 'owner', port: '22').submit() as HostAccepted).host;

RemcodeSession api({String folder = '~/Code/api', String command = 'claude'}) => RemcodeSession(
      host: laptop(),
      name: SessionName('api'),
      command: command,
      folder: Folder(folder),
      added: DateTime.utc(2026, 11, 18),
      lastConnected: null,
    );

final phone = TerminalSize(columns: 45, rows: 30);

void main() {
  late FakeTmuxHost tmux;
  late FakeSshLink link;
  late FakeSessionStore store;
  late FakeHostStore hosts;
  late FakeNotices notices;
  late FakeClock clock;
  late SessionShelf shelf;

  OpenSession opening() => OpenSession(link: link, shelf: shelf, store: store, hosts: hosts, notices: notices, clock: clock);

  setUp(() {
    tmux = FakeTmuxHost();
    link = FakeSshLink(tmux);
    store = FakeSessionStore();
    hosts = FakeHostStore();
    notices = FakeNotices();
    clock = FakeClock();
    shelf = SessionShelf([api()]);
  });

  group('AMissingTmuxSessionIsSetUpFirst', () {
    test('a missing tmux session is created in the folder and the command typed into it', () async {
      await opening().open(api(), phone);

      expect(tmux.sessions['api']!.folder, '/home/owner/Code/api');
      expect(tmux.sessions['api']!.typed, ['claude']);
    });

    test('nothing is set up when the tmux session already exists', () async {
      tmux.sessions['api'] = FakeTmuxSession('api');

      await opening().open(api(), phone);

      expect(tmux.received.whereType<NewDetachedSession>(), isEmpty);
    });

    test('nothing is set up when the folder is not on the host', () async {
      await opening().open(api(folder: '~/nowhere'), phone);

      expect(tmux.received.whereType<NewDetachedSession>(), isEmpty);
      expect(tmux.received.whereType<TypeIntoSession>(), isEmpty);
    });

    test('it is created detached, before the phone attaches', () async {
      await opening().open(api(), phone);

      final kinds = tmux.received.map((c) => c.runtimeType).toList();
      expect(kinds.indexOf(NewDetachedSession), lessThan(kinds.indexOf(AttachOrCreate)));
      expect(kinds.indexOf(TypeIntoSession), lessThan(kinds.indexOf(AttachOrCreate)));
    });
  });

  group('AnExistingTmuxSessionIsJoinedAsItIs', () {
    test('a tmux session already running is attached to and nothing is typed', () async {
      tmux.sessions['api'] = FakeTmuxSession('api', program: 'claude');

      await opening().open(api(), phone);

      expect(tmux.sessions['api']!.typed, isEmpty);
      expect(tmux.received.whereType<NewDetachedSession>(), isEmpty);
      expect(tmux.sessions['api']!.attached, 1);
    });

    test('a session started on the laptop under the same name is the one attached to', () async {
      tmux.sessions['api'] = FakeTmuxSession('api', attached: 1);

      await opening().open(api(), phone);

      expect(tmux.sessions['api']!.attached, 2);
    });
  });

  group('AMissingFolderStopsTheSetUp', () {
    test('a folder not on the host stops before anything is created, and the owner is sent to edit', () async {
      final outcome = await opening().open(api(folder: '~/Code/gone'), phone);

      expect(outcome, isA<FolderNotFound>());
      expect(notices.said, contains('~/Code/gone was not found on Laptop'));
      expect(tmux.received.whereType<NewDetachedSession>(), isEmpty);
      expect(tmux.received.whereType<AttachOrCreate>(), isEmpty);
    });

    test('a missing folder does not matter when the tmux session already exists', () async {
      tmux.sessions['api'] = FakeTmuxSession('api');

      expect(await opening().open(api(folder: '~/Code/gone'), phone), isA<Opened>());
    });
  });

  group('NoTmuxOnTheHostStopsTheOpening', () {
    test('a host without tmux stops the opening with its name, and changes nothing', () async {
      tmux.tmuxInstalled = false;

      final outcome = await opening().open(api(), phone);

      expect(outcome, isA<NoTmux>());
      expect(notices.said, contains("tmux isn't installed on Laptop"));
      expect(tmux.sessions, isEmpty);
    });
  });

  group('AMissingCommandIsTheShellsToReport', () {
    test('a command the host does not have is still typed, so the shell reports it in the terminal', () async {
      await opening().open(api(command: 'not-installed-llm'), phone);

      expect(tmux.sessions['api']!.typed, ['not-installed-llm']);
    });
  });

  group('AttachingOpensATmuxClientInAPty', () {
    test('the attachment starts attaching, for the session, at the phone size', () async {
      final outcome = await opening().open(api(), phone) as Opened;

      expect(outcome.attachment.status, AttachmentStatus.attaching);
      expect(outcome.attachment.sessionName, SessionName('api'));
      expect(link.ptys.single.size, phone);
    });

    test('no pty is opened over a link that has dropped', () async {
      link.drop();

      final outcome = await opening().open(api(), phone);

      expect(outcome, isA<LinkDown>());
      expect(link.ptys, isEmpty);
    });
  });

  group('ThePtyStartsAtTheLaidOutSize', () {
    Glados2(any.intInRange(10, 300), any.intInRange(5, 120)).test('the pty opens at the laid-out size, never a guess',
        (columns, rows) async {
      link = FakeSshLink(FakeTmuxHost());
      final size = TerminalSize(columns: columns, rows: rows);

      await opening().open(api(), size);

      expect(link.ptys.single.size, size);
    });
  });

  group('OpeningASessionTurnsItsMouseOn', () {
    test('opening turns mouse mode on for that session and leaves it on', () async {
      await opening().open(api(), phone);

      expect(tmux.sessions['api']!.mouseOn, isTrue);
      expect(tmux.received.whereType<TurnMouseOn>().single.name, SessionName('api'));
    });
  });

  group('TheClientUsedLastSetsTheSize', () {
    test('opening sets the session to be sized by whichever client was used last', () async {
      await opening().open(api(), phone);

      expect(tmux.received.whereType<SizeByLatestClient>(), hasLength(1));
    });
  });

  group('OpeningARemcodeSessionAttachesToIt', () {
    test('opening attaches to the tmux session of the same name on its host', () async {
      await opening().open(api(), phone);

      expect(tmux.received.whereType<AttachOrCreate>().single.name, SessionName('api'));
    });
  });

  group('GettingIntoASessionRecordsWhen', () {
    test('last connected is set when the first screen arrives, not when the open was tried', () async {
      final outcome = await opening().open(api(), phone) as Opened;
      expect(store.saved.where((s) => s.lastConnected != null), isEmpty);

      clock.advance(const Duration(seconds: 2));
      link.ptys.single.emit('\x1b[H\x1b[2J');
      await Future<void>.delayed(Duration.zero);

      expect(outcome.attachment.status, AttachmentStatus.attached);
      expect(store.saved.single.lastConnected, clock.now());
    });

    test('a session whose opening failed is still never connected', () async {
      tmux.tmuxInstalled = false;

      await opening().open(api(), phone);

      expect(store.saved.where((s) => s.lastConnected != null), isEmpty);
    });
  });

  group('ThePhoneNeverEndsASession', () {
    test('opening, attaching and detaching send nothing that ends a session', () async {
      final outcome = await opening().open(api(), phone) as Opened;
      opening().detach(outcome);

      expect(tmux.received.where((c) => c.endsASession), isEmpty);
      expect(link.ptys.single.closedByPhone, isTrue);
      expect(tmux.sessions.containsKey('api'), isTrue);
    });
  });
}
