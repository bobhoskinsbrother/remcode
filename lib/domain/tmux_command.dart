import 'folder.dart';
import 'owner_confirmation.dart';
import 'session_name.dart';
import 'shell_word.dart';

class CommandResult {
  const CommandResult({required this.exitCode, required this.stdout, required this.stderr});

  const CommandResult.ok(this.stdout)
      : exitCode = 0,
        stderr = '';

  final int exitCode;
  final String stdout;
  final String stderr;

  bool get succeeded => exitCode == 0;
}

class SessionTarget {
  const SessionTarget(this.name);

  final SessionName name;

  String get session => ShellWord('=${name.text}').quoted;

  String get pane => ShellWord('=${name.text}:').quoted;

  String get asName => ShellWord(name.text).quoted;
}

sealed class TmuxCommand {
  static const _usualBinFolders = r'PATH="$PATH:/opt/homebrew/bin:/usr/local/bin:$HOME/.local/bin:$HOME/bin"';

  String get tmuxLine;

  bool get endsASession => false;

  String get line => 'sh -c ${ShellWord('$_usualBinFolders; $tmuxLine').quoted}';
}

class ListSessions extends TmuxCommand {
  static const format = '#{session_name}\t#{session_windows}\t#{session_attached}\t#{session_activity}';

  @override
  String get tmuxLine => 'tmux -u list-sessions -F ${ShellWord(format).quoted}';
}

class FindFolder extends TmuxCommand {
  FindFolder(this.folder);

  final Folder folder;

  @override
  String get tmuxLine => 'test -d ${folder.shellWord}';
}

class NewDetachedSession extends TmuxCommand {
  NewDetachedSession(this.name, this.folder);

  final SessionName name;
  final Folder folder;

  @override
  String get tmuxLine => 'tmux new-session -d -s ${SessionTarget(name).asName} -c ${folder.shellWord}';
}

class TypeIntoSession extends TmuxCommand {
  TypeIntoSession(this.name, this.text);

  final SessionName name;
  final String text;

  @override
  String get tmuxLine => 'tmux send-keys -t ${SessionTarget(name).pane} ${ShellWord(text).quoted} Enter';
}

class AttachOrCreate extends TmuxCommand {
  AttachOrCreate(this.name);

  final SessionName name;

  @override
  String get tmuxLine => 'exec tmux -u new-session -A -s ${SessionTarget(name).asName}';
}

class TurnMouseOn extends TmuxCommand {
  TurnMouseOn(this.name);

  final SessionName name;

  @override
  String get tmuxLine => 'tmux set-option -t ${SessionTarget(name).pane} mouse on';
}

class SizeByLatestClient extends TmuxCommand {
  SizeByLatestClient(this.name);

  final SessionName name;

  @override
  String get tmuxLine => 'tmux set-option -w -t ${SessionTarget(name).pane} window-size latest';
}

class LeaveHistory extends TmuxCommand {
  LeaveHistory(this.name);

  final SessionName name;

  @override
  String get tmuxLine => 'tmux send-keys -t ${SessionTarget(name).pane} -X cancel';
}

class ReadHistoryShown extends TmuxCommand {
  ReadHistoryShown(this.name);

  final SessionName name;

  @override
  String get tmuxLine => 'tmux -u display-message -p -t ${SessionTarget(name).pane} ${ShellWord('#{pane_in_mode}').quoted}';
}

class ReadPaneInput extends TmuxCommand {
  ReadPaneInput(this.name);

  final SessionName name;

  @override
  String get tmuxLine => 'tmux -u display-message -p -t ${SessionTarget(name).pane} '
      '${ShellWord('#{pane_in_mode} #{mouse_any_flag}').quoted}';
}

class ReadRunningProgram extends TmuxCommand {
  ReadRunningProgram(this.name);

  final SessionName name;

  @override
  String get tmuxLine => 'tmux -u display-message -p -t ${SessionTarget(name).pane} '
      '${ShellWord('#{pane_current_command}\t#{pane_current_path}').quoted}';
}

class EndSession extends TmuxCommand {
  EndSession(this.name, OwnerConfirmation confirmation) {
    if (confirmation.name != name) {
      throw ArgumentError('the owner confirmed ending ${confirmation.name}, not $name');
    }
  }

  final SessionName name;

  @override
  bool get endsASession => true;

  @override
  String get tmuxLine => 'tmux kill-session -t ${SessionTarget(name).session}';
}
