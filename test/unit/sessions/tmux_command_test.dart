import 'package:glados/glados.dart';
import 'package:remcode/domain/folder.dart';
import 'package:remcode/domain/owner_confirmation.dart';
import 'package:remcode/domain/session_name.dart';
import 'package:remcode/domain/tmux_command.dart';

final api = SessionName('api');

List<TmuxCommand> everyCommandThatCannotEnd() => [
      ListSessions(),
      FindFolder(Folder('~/Code/api')),
      NewDetachedSession(api, Folder('~/Code/api')),
      TypeIntoSession(api, 'claude'),
      AttachOrCreate(api),
      TurnMouseOn(api),
      SizeByLatestClient(api),
      LeaveHistory(api),
      ReadHistoryShown(api),
      ReadPaneInput(api),
      ReadRunningProgram(api),
    ];

void main() {
  group('TmuxIsLookedForWhereItIsUsuallyInstalled', () {
    test('every command runs under /bin/sh with the usual bin folders added to PATH', () {
      for (final command in everyCommandThatCannotEnd()) {
        expect(command.line, startsWith("sh -c '"));
        expect(command.line, contains(r'PATH="$PATH:/opt/homebrew/bin:/usr/local/bin:$HOME/.local/bin:$HOME/bin"'));
      }
    });
  });

  group('the commands remcode sends', () {
    test('listing asks for name, windows, attached clients and last activity, tab separated', () {
      expect(ListSessions().line,
          contains("tmux -u list-sessions -F '\\''#{session_name}\t#{session_windows}\t#{session_attached}\t#{session_activity}'\\''"));
    });

    test('a new session is created detached, in its folder, with the home folder expanded on the host', () {
      expect(NewDetachedSession(api, Folder('~/Code/api')).line,
          contains(r"tmux new-session -d -s '\''api'\'' -c "));
      expect(NewDetachedSession(api, Folder('~/Code/api')).line, contains(r'"$HOME"/'));
    });

    test('the command is typed into the shell, then Enter, aimed at the exact session', () {
      final line = TypeIntoSession(api, 'claude').line;
      expect(line, contains("send-keys -t '\\''=api:'\\'' '\\''claude'\\'' Enter"));
    });

    test('attaching is attach-or-create, forced to UTF-8', () {
      expect(AttachOrCreate(api).line, contains("exec tmux -u new-session -A -s '\\''api'\\''"));
    });

    test('mouse mode is set on the one session, not globally', () {
      final line = TurnMouseOn(api).line;
      expect(line, contains("set-option -t '\\''=api:'\\'' mouse on"));
      expect(line, isNot(contains(' -g ')));
    });

    test('sizing follows whichever client was used last', () {
      expect(SizeByLatestClient(api).line, contains('window-size latest'));
    });

    test('leaving history cancels copy mode on that session only', () {
      expect(LeaveHistory(api).line, contains("send-keys -t '\\''=api:'\\'' -X cancel"));
    });

    test('reading what is running asks tmux for the active pane program and folder', () {
      expect(ReadRunningProgram(api).line, contains('tmux -u display-message'));
      expect(ReadRunningProgram(api).line, contains('#{pane_current_command}'));
      expect(ReadRunningProgram(api).line, contains('#{pane_current_path}'));
    });

    test('a name with a quote cannot break out of its quoting', () {
      final line = TypeIntoSession(api, "echo 'hi'; rm -rf ~").line;
      expect(line, contains("echo '\\''\\'\\'''\\''hi"));
    });
  });

  group('ASessionEndsOnlyWhenTheOwnerConfirmsEndingIt', () {
    test('no command but ending ends a session', () {
      for (final command in everyCommandThatCannotEnd()) {
        expect(command.endsASession, isFalse, reason: command.runtimeType.toString());
        expect(command.line, isNot(contains('kill-session')));
      }
    });

    test('ending is the only command that ends a session, and it needs the owner\'s confirmation', () {
      final end = EndSession(api, OwnerConfirmation.given(api));

      expect(end.endsASession, isTrue);
      expect(end.line, contains("kill-session -t '\\''=api'\\''"));
    });

    test('a confirmation for one session cannot end another', () {
      expect(() => EndSession(SessionName('web'), OwnerConfirmation.given(api)), throwsArgumentError);
    });
  });

  group('TheTmuxServerAndWindowsAreNeverEnded', () {
    test('no command remcode can build ends a window or the server', () {
      final all = [...everyCommandThatCannotEnd(), EndSession(api, OwnerConfirmation.given(api))];
      for (final command in all) {
        expect(command.line, isNot(contains('kill-server')));
        expect(command.line, isNot(contains('kill-window')));
        expect(command.line, isNot(contains('kill-pane')));
      }
    });

    Glados(any.letterOrDigits).test('whatever a session is called or typed into it, nothing kills', (text) {
      final name = SessionName(text.isEmpty ? 'x' : text);
      for (final command in [TypeIntoSession(name, text), AttachOrCreate(name), TurnMouseOn(name)]) {
        expect(command.endsASession, isFalse);
      }
    });
  });
}
