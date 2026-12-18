import 'package:glados/glados.dart';
import 'package:remcode/domain/folder.dart';
import 'package:remcode/domain/host.dart';
import 'package:remcode/domain/remcode_session.dart';
import 'package:remcode/domain/session_name.dart';
import 'package:remcode/domain/session_shelf.dart';

Host host(String name) =>
    (HostForm(label: '', hostname: name, username: 'owner', port: '22').submit() as HostAccepted).host;

final t0 = DateTime.utc(2026, 11, 18, 9);

RemcodeSession session(String name, {String on = 'laptop', DateTime? lastConnected, DateTime? added}) => RemcodeSession(
      host: host(on),
      name: SessionName(name),
      command: 'claude',
      folder: Folder('~/Code/api'),
      added: added ?? t0,
      lastConnected: lastConnected,
    );

List<String> names(SessionShelf shelf) => shelf.ordered.map((s) => s.name.text).toList();

void main() {
  group('config defaults', () {
    test('codex is offered after claude and opencode, keeping claude as the default', () {
      expect(SessionShelf.commandsOffered, ['claude', 'opencode', 'codex']);
    });
  });

  group('RemcodeSession fields', () {
    test('a session holds its host, name, command, folder, when it was added and when last connected', () {
      final s = session('api', lastConnected: t0.add(const Duration(hours: 1)));

      expect(s.host, host('laptop'));
      expect(s.name, SessionName('api'));
      expect(s.command, 'claude');
      expect(s.folder, Folder('~/Code/api'));
      expect(s.added, t0);
      expect(s.lastConnected, t0.add(const Duration(hours: 1)));
    });

    test('last connected may be absent, meaning never', () {
      expect(session('api').lastConnected, isNull);
      expect(session('api').hasNeverConnected, isTrue);
    });
  });

  group('TheSessionListIsMostRecentFirst', () {
    test('most recently connected first', () {
      final shelf = SessionShelf([
        session('old', lastConnected: t0),
        session('new', lastConnected: t0.add(const Duration(days: 1))),
        session('mid', lastConnected: t0.add(const Duration(hours: 1))),
      ]);

      expect(names(shelf), ['new', 'mid', 'old']);
    });

    test('never-connected sessions come after all the others, most recently added first', () {
      final shelf = SessionShelf([
        session('never-old', added: t0),
        session('connected', lastConnected: t0, added: t0),
        session('never-new', added: t0.add(const Duration(hours: 1))),
      ]);

      expect(names(shelf), ['connected', 'never-new', 'never-old']);
    });

    test('two sessions connected at the same moment are ordered by when they were added, newest first', () {
      final shelf = SessionShelf([
        session('first', lastConnected: t0, added: t0),
        session('second', lastConnected: t0, added: t0.add(const Duration(minutes: 1))),
      ]);

      expect(names(shelf), ['second', 'first']);
    });

    test('an empty shelf and a shelf of one are trivially ordered', () {
      expect(names(SessionShelf([])), isEmpty);
      expect(names(SessionShelf([session('only')])), ['only']);
    });

    Glados(any.list(any.combine2(any.intInRange(0, 1000), any.bool, (int minutes, bool connected) => (minutes, connected))))
        .test('whatever the sessions, the order never puts an older connection above a newer one', (rows) {
      final shelf = SessionShelf([
        for (final (i, (minutes, connected)) in rows.indexed)
          session('s$i',
              lastConnected: connected ? t0.add(Duration(minutes: minutes)) : null,
              added: t0.add(Duration(minutes: i))),
      ]);
      final ordered = shelf.ordered;
      for (var i = 1; i < ordered.length; i++) {
        final a = ordered[i - 1];
        final b = ordered[i];
        if (a.lastConnected != null && b.lastConnected != null) {
          expect(!a.lastConnected!.isBefore(b.lastConnected!), isTrue);
        }
        if (a.lastConnected == null) expect(b.lastConnected, isNull);
      }
    });
  });

  group('RemcodeSessionNamesAreUniquePerHost', () {
    test('a second session of the same name on the same host is refused', () {
      final shelf = SessionShelf([session('api')]);

      expect(shelf.add(session('api')), isA<NameTaken>());
      expect(shelf.ordered, hasLength(1));
    });

    test('the same name on another host is fine', () {
      final shelf = SessionShelf([session('api')]);

      expect(shelf.add(session('api', on: 'desktop')), isA<Added>());
      expect(shelf.ordered, hasLength(2));
    });

    Glados(any.list(any.choose(['a', 'b', 'c']))).test('no sequence of adds puts two of one name on one host', (adds) {
      final shelf = SessionShelf([]);
      for (final name in adds) {
        shelf.add(session(name));
      }
      final keys = shelf.ordered.map((s) => '${s.host.addressKey}/${s.name.text}').toList();
      expect(keys.toSet().length, keys.length);
    });
  });

  group('GettingIntoASessionRecordsWhen', () {
    test('connecting records the moment', () {
      final shelf = SessionShelf([session('api')]);
      final at = t0.add(const Duration(hours: 3));

      shelf.connected(session('api'), at);

      expect(shelf.ordered.single.lastConnected, at);
    });
  });

  group('EditingASessionChangesOnlyThePhonesEntry', () {
    test('editing changes the name, command and folder of the phone entry', () {
      final shelf = SessionShelf([session('api')]);

      shelf.edit(session('api'), name: SessionName('api2'), command: 'opencode', folder: Folder('~/x'));

      final edited = shelf.ordered.single;
      expect(edited.name.text, 'api2');
      expect(edited.command, 'opencode');
      expect(edited.folder, Folder('~/x'));
    });

    test('an edit to a name already on that host is refused', () {
      final shelf = SessionShelf([session('api'), session('web')]);

      expect(shelf.edit(session('web'), name: SessionName('api'), command: 'claude', folder: Folder('~')), isA<NameTaken>());
    });

    for (final (name, command, folder) in [('', 'claude', '~'), ('api', '', '~'), ('api', 'claude', '')]) {
      test('an edit leaving name "$name", command "$command" or folder "$folder" empty is refused', () {
        final shelf = SessionShelf([session('api')]);

        expect(shelf.edit(session('api'), name: SessionName(name), command: command, folder: Folder(folder)),
            isA<SomethingMissing>());
      });
    }
  });

  group('DeletingASessionKeepsItsTmuxSessionByDefault', () {
    test('deleting removes the phone entry', () {
      final shelf = SessionShelf([session('api'), session('web')]);

      shelf.delete(session('api'));

      expect(names(shelf), ['web']);
    });
  });

  group('the shelf answers which sessions are on a host', () {
    test('sessions on a host are only those on it', () {
      final shelf = SessionShelf([session('a'), session('b', on: 'desktop'), session('c')]);

      expect(shelf.on(host('laptop')).map((s) => s.name.text), unorderedEquals(['a', 'c']));
    });

    test('the most recently connected session is the one the fingerprint returns to', () {
      final shelf = SessionShelf([
        session('old', lastConnected: t0),
        session('new', lastConnected: t0.add(const Duration(hours: 1))),
      ]);

      expect(shelf.mostRecentlyConnected?.name.text, 'new');
      expect(SessionShelf([]).mostRecentlyConnected, isNull);
    });
  });
}
