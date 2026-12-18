import 'package:glados/glados.dart';
import 'package:remcode/application/session_switcher.dart';
import 'package:remcode/domain/folder.dart';
import 'package:remcode/domain/host.dart';
import 'package:remcode/domain/remcode_session.dart';
import 'package:remcode/domain/session_name.dart';
import 'package:remcode/domain/session_shelf.dart';

Host host(String name, {String label = ''}) =>
    (HostForm(label: label, hostname: name, username: 'owner', port: '22').submit() as HostAccepted).host;

final t0 = DateTime.utc(2026, 11, 18, 9);

RemcodeSession session(String name, {DateTime? lastConnected, String command = 'claude'}) => RemcodeSession(
      host: host('api-laptop', label: 'Laptop'),
      name: SessionName(name),
      command: command,
      folder: Folder('~/Code/api'),
      added: t0,
      lastConnected: lastConnected,
    );

class RecordingSwitches implements SwitchActions {
  final List<String> log = [];

  @override
  Future<void> detach(RemcodeSession session) async => log.add('detach ${session.name.text}');

  @override
  Future<void> open(RemcodeSession session) async => log.add('open ${session.name.text}');
}

void main() {
  group('TheButtonShowsEverySessionAndAddNew', () {
    test('the list shows every session, most recent first, then add new session', () {
      final shelf = SessionShelf([
        session('old', lastConnected: t0),
        session('new', lastConnected: t0.add(const Duration(hours: 1))),
        session('never'),
      ]);

      final list = SessionSwitcher(shelf: shelf, actions: RecordingSwitches()).list(now: t0.add(const Duration(hours: 2)));

      expect(list.rows.map((r) => r.name), ['new', 'old', 'never']);
      expect(list.endsWithAddNew, isTrue);
    });

    test('each row shows its name, host, command and when last connected, or never', () {
      final shelf = SessionShelf([
        session('api', lastConnected: t0, command: 'opencode'),
        session('never'),
      ]);

      final rows = SessionSwitcher(shelf: shelf, actions: RecordingSwitches()).list(now: t0.add(const Duration(hours: 3))).rows;

      expect(rows.first.name, 'api');
      expect(rows.first.id, session('api').key);
      expect(rows.first.hostName, 'Laptop');
      expect(rows.first.command, 'opencode');
      expect(rows.first.lastConnected, '3h ago');
      expect(rows.last.lastConnected, 'never');
    });

    for (final (ago, label) in [
      (const Duration(seconds: 30), 'just now'),
      (const Duration(minutes: 1), '1m ago'),
      (const Duration(minutes: 59), '59m ago'),
      (const Duration(hours: 1), '1h ago'),
      (const Duration(hours: 23), '23h ago'),
      (const Duration(days: 1), '1d ago'),
    ]) {
      test('connected ${ago.inSeconds}s ago reads "$label"', () {
        final shelf = SessionShelf([session('api', lastConnected: t0)]);

        final row = SessionSwitcher(shelf: shelf, actions: RecordingSwitches()).list(now: t0.add(ago)).rows.single;

        expect(row.lastConnected, label);
      });
    }

    test('the list does not say whether a tmux session is running', () {
      final row = SessionSwitcher(shelf: SessionShelf([session('api')]), actions: RecordingSwitches())
          .list(now: t0)
          .rows
          .single;

      expect(row.toString(), isNot(contains('running')));
    });

    test('with no sessions the list is only add new session', () {
      final list = SessionSwitcher(shelf: SessionShelf([]), actions: RecordingSwitches()).list(now: t0);

      expect(list.rows, isEmpty);
      expect(list.endsWithAddNew, isTrue);
    });
  });

  group('ChoosingAnotherSessionSwitchesToIt', () {
    test('choosing another session detaches the current one, then opens the chosen', () async {
      final actions = RecordingSwitches();
      final switcher = SessionSwitcher(shelf: SessionShelf([session('a'), session('b')]), actions: actions);

      await switcher.choose(current: session('a'), chosen: session('b'));

      expect(actions.log, ['detach a', 'open b']);
    });

    test('choosing the session already open does nothing', () async {
      final actions = RecordingSwitches();
      final switcher = SessionSwitcher(shelf: SessionShelf([session('a')]), actions: actions);

      await switcher.choose(current: session('a'), chosen: session('a'));

      expect(actions.log, isEmpty);
    });

    test('two quick switches each detach what was open before opening the next', () async {
      final actions = RecordingSwitches();
      final switcher = SessionSwitcher(shelf: SessionShelf([session('a'), session('b'), session('c')]), actions: actions);

      await Future.wait([
        switcher.choose(current: session('a'), chosen: session('b')),
        switcher.choose(current: session('b'), chosen: session('c')),
      ]);

      expect(actions.log, ['detach a', 'open b', 'detach b', 'open c']);
    });

    Glados(any.list(any.choose(['a', 'b', 'c']))).test('every switch detaches before it opens', (choices) async {
      final actions = RecordingSwitches();
      final switcher =
          SessionSwitcher(shelf: SessionShelf([session('a'), session('b'), session('c')]), actions: actions);
      var current = 'a';
      for (final chosen in choices) {
        await switcher.choose(current: session(current), chosen: session(chosen));
        current = chosen;
      }
      for (var i = 0; i < actions.log.length; i += 2) {
        expect(actions.log[i], startsWith('detach'));
        expect(actions.log[i + 1], startsWith('open'));
      }
    });
  });
}
