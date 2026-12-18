import 'package:glados/glados.dart';
import 'package:remcode/application/session_actions.dart';
import 'package:remcode/domain/folder.dart';
import 'package:remcode/domain/host.dart';
import 'package:remcode/domain/remcode_session.dart';
import 'package:remcode/domain/session_name.dart';
import 'package:remcode/domain/session_shelf.dart';
import 'package:remcode/domain/tmux_command.dart';

import '../../support/fakes.dart';

Host host(String name) =>
    (HostForm(label: '', hostname: name, username: 'owner', port: '22').submit() as HostAccepted).host;

RemcodeSession session(String name, {String on = 'laptop'}) => RemcodeSession(
      host: host(on),
      name: SessionName(name),
      command: 'claude',
      folder: Folder('~/Code/api'),
      added: DateTime.utc(2026, 11, 18),
      lastConnected: null,
    );

class FakeConfirmer implements EndConfirmer {
  FakeConfirmer(this.answer);

  bool answer;
  final List<String> asked = [];

  @override
  Future<bool> confirmEnding(List<RemcodeSession> sessions) async {
    asked.add(sessions.map((s) => s.name.text).join(','));
    return answer;
  }
}

void main() {
  late FakeTmuxHost tmux;
  late FakeSessionStore store;
  late FakeHostStore hosts;
  late FakeConfirmer confirmer;
  late SessionShelf shelf;

  SessionActions actions() => SessionActions(
        shelf: shelf,
        store: store,
        hosts: hosts,
        confirmer: confirmer,
        linkTo: (h) async => FakeSshLink(tmux),
      );

  setUp(() {
    tmux = FakeTmuxHost()
      ..sessions['api'] = FakeTmuxSession('api')
      ..sessions['web'] = FakeTmuxSession('web');
    store = FakeSessionStore();
    hosts = FakeHostStore()..saved = [host('laptop'), host('desktop')];
    confirmer = FakeConfirmer(true);
    shelf = SessionShelf([session('api'), session('web'), session('db', on: 'desktop')]);
  });

  group('EditingASessionChangesOnlyThePhonesEntry', () {
    test('an edit saves the phone entry and sends nothing to the host', () async {
      await actions().edit(session('api'), name: SessionName('api2'), command: 'opencode', folder: Folder('~/x'));

      expect(store.saved.map((s) => s.name.text), contains('api2'));
      expect(tmux.received, isEmpty);
      expect(tmux.sessions.keys, containsAll(['api', 'web']));
    });
  });

  group('AChangedCommandWaitsForTheNextSetUp', () {
    test('changing the command of a running session types nothing into it', () async {
      await actions().edit(session('api'), name: SessionName('api'), command: 'opencode', folder: Folder('~'));

      expect(tmux.sessions['api']!.typed, isEmpty);
    });
  });

  group('DeletingASessionKeepsItsTmuxSessionByDefault', () {
    test('deleting with keep removes only the phone entry', () async {
      await actions().delete(session('api'), endItToo: false);

      expect(store.saved.map((s) => s.name.text), isNot(contains('api')));
      expect(tmux.sessions.containsKey('api'), isTrue);
      expect(confirmer.asked, isEmpty);
    });
  });

  group('DeletingASessionCanEndItsTmuxSessionToo', () {
    test('deleting with end asks to confirm, then ends it on the host and removes the entry', () async {
      await actions().delete(session('api'), endItToo: true);

      expect(confirmer.asked, ['api']);
      expect(tmux.sessions.containsKey('api'), isFalse);
      expect(store.saved.map((s) => s.name.text), isNot(contains('api')));
    });

    test('declining the confirmation ends nothing and deletes nothing', () async {
      confirmer.answer = false;

      await actions().delete(session('api'), endItToo: true);

      expect(tmux.sessions.containsKey('api'), isTrue);
      expect(shelf.ordered.map((s) => s.name.text), contains('api'));
    });
  });

  group('EndingFromTheListKeepsThePhonesEntry', () {
    test('ending from the list ends the tmux session and keeps the entry', () async {
      await actions().end(session('api'));

      expect(tmux.sessions.containsKey('api'), isFalse);
      expect(shelf.ordered.map((s) => s.name.text), contains('api'));
    });
  });

  group('EndingAlwaysAsksFirst', () {
    test('every end asks to confirm before anything is sent', () async {
      confirmer.answer = false;

      await actions().end(session('api'));

      expect(confirmer.asked, ['api']);
      expect(tmux.received.where((c) => c.endsASession), isEmpty);
    });
  });

  group('ConfirmingEndsTheTmuxSession', () {
    test('a confirmed end sends exactly one end, for that session', () async {
      await actions().end(session('api'));

      final ends = tmux.received.whereType<EndSession>().toList();
      expect(ends, hasLength(1));
      expect(ends.single.name, SessionName('api'));
    });
  });

  group('DeletingAHostDeletesItsSessions', () {
    test('deleting a host with keep removes it and its sessions from the phone, ending nothing', () async {
      await actions().deleteHost(host('laptop'), endThemToo: false);

      expect(hosts.saved.map((h) => h.hostname), ['desktop']);
      expect(store.saved.map((s) => s.name.text), ['db']);
      expect(tmux.sessions.keys, containsAll(['api', 'web']));
    });

    test('deleting a host with end asks once for all its sessions, then ends them', () async {
      await actions().deleteHost(host('laptop'), endThemToo: true);

      expect(confirmer.asked, hasLength(1));
      expect(tmux.sessions, isEmpty);
    });
  });

  group('ASessionEndsOnlyWhenTheOwnerConfirmsEndingIt', () {
    Glados2(any.list(any.intInRange(0, 4)), any.list(any.bool)).test(
        'across any mix of edits, deletes, ends and answers, an end is sent only after a yes', (moves, answers) async {
      tmux = FakeTmuxHost()..sessions['api'] = FakeTmuxSession('api');
      shelf = SessionShelf([session('api')]);
      var yeses = 0;
      for (final (i, move) in moves.indexed) {
        final answer = i < answers.length && answers[i];
        confirmer.answer = answer;
        final asksBefore = confirmer.asked.length;
        await [
          () => actions().edit(session('api'), name: SessionName('api'), command: 'claude', folder: Folder('~')),
          () => actions().delete(session('api'), endItToo: false),
          () => actions().delete(session('api'), endItToo: true),
          () => actions().end(session('api')),
        ][move]();
        if (confirmer.asked.length > asksBefore && answer) yeses++;
        shelf = SessionShelf([session('api')]);
      }
      expect(tmux.received.where((c) => c.endsASession).length, lessThanOrEqualTo(yeses));
    });
  });
}
