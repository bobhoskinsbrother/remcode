import 'package:glados/glados.dart';
import 'package:remcode/domain/tmux_command.dart';
import 'package:remcode/domain/tmux_listing.dart';

TmuxListing read(int exitCode, String stdout, [String stderr = '']) =>
    TmuxListing.read(CommandResult(exitCode: exitCode, stdout: stdout, stderr: stderr), hostName: 'api-laptop');

void main() {
  group('TmuxSession fields', () {
    test('each line gives a name, its window count, attached clients and last activity', () {
      final listing = read(0, 'api\t3\t1\t1763456400\n') as RunningSessions;
      final session = listing.sessions.single;

      expect(session.name, 'api');
      expect(session.windows, 3);
      expect(session.attachedClients, 1);
      expect(session.lastActivity, DateTime.fromMillisecondsSinceEpoch(1763456400 * 1000, isUtc: true));
    });

    test('a zero activity time is no known activity', () {
      final listing = read(0, 'api\t1\t0\t0\n') as RunningSessions;

      expect(listing.sessions.single.lastActivity, isNull);
    });
  });

  group('RunningTmuxSessionsAreMostRecentFirst', () {
    test('the most recently active session comes first', () {
      final listing = read(0, 'old\t1\t0\t100\nnew\t1\t0\t300\nmid\t1\t0\t200\n') as RunningSessions;

      expect(listing.sessions.map((s) => s.name), ['new', 'mid', 'old']);
    });
  });

  group('NoTmuxServerIsAnEmptyList', () {
    for (final stderr in [
      'no server running on /tmp/tmux-1000/default',
      'error connecting to /tmp/tmux-1000/default (No such file or directory)',
    ]) {
      test('"$stderr" is no sessions, not a problem', () {
        final listing = read(1, '', stderr);

        expect(listing, isA<RunningSessions>());
        expect((listing as RunningSessions).sessions, isEmpty);
        expect(listing.problem, isNull);
      });
    }

    test('a running server with sessions is not read as empty', () {
      expect((read(0, 'api\t1\t0\t1\n') as RunningSessions).sessions, isNotEmpty);
    });

    test('one, and many, sessions', () {
      expect((read(0, 'a\t1\t0\t1\n') as RunningSessions).sessions, hasLength(1));
      final many = List.generate(50, (i) => 's$i\t1\t0\t$i').join('\n');
      expect((read(0, many) as RunningSessions).sessions, hasLength(50));
    });
  });

  group('NoTmuxIsAProblem', () {
    test('tmux not found is a problem named for the host', () {
      final listing = read(127, '', 'sh: 1: tmux: not found');

      expect(listing, isA<TmuxMissing>());
      expect(listing.problem, "tmux isn't installed on api-laptop");
    });

    test('any other tmux error is a problem in tmux\'s own words', () {
      final listing = read(1, '', 'some other failure');

      expect(listing.problem, 'some other failure');
    });
  });

  group('reading never crashes', () {
    Glados(any.letterOrDigits).test('any text from tmux reads as something', (garbage) {
      expect(() => read(0, garbage), returnsNormally);
    });

    test('a line with missing fields is read with what it has', () {
      final listing = read(0, 'api\n') as RunningSessions;

      expect(listing.sessions.single.name, 'api');
      expect(listing.sessions.single.windows, 0);
    });

    test('a session name holding a tab-free odd character survives', () {
      final listing = read(0, 'ápi-x_1\t2\t0\t5\n') as RunningSessions;

      expect(listing.sessions.single.name, 'ápi-x_1');
    });
  });
}
