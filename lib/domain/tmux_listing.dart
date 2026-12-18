import 'tmux_command.dart';

class TmuxSessionInfo {
  const TmuxSessionInfo({required this.name, required this.windows, required this.attachedClients, required this.lastActivity});

  TmuxSessionInfo.fromLine(String line) : this._fromFields(line.split('\t'));

  TmuxSessionInfo._fromFields(List<String> fields)
      : name = fields.first,
        windows = _FieldList(fields).intAt(1),
        attachedClients = _FieldList(fields).intAt(2),
        lastActivity = _FieldList(fields).timeAt(3);

  final String name;
  final int windows;
  final int attachedClients;
  final DateTime? lastActivity;
}

class _FieldList {
  const _FieldList(this.fields);

  final List<String> fields;

  int intAt(int index) => index < fields.length ? int.tryParse(fields[index].trim()) ?? 0 : 0;

  DateTime? timeAt(int index) {
    final seconds = intAt(index);
    return seconds > 0 ? DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true) : null;
  }
}

sealed class TmuxListing {
  factory TmuxListing.read(CommandResult result, {required String hostName}) => <(bool, TmuxListing Function())>[
        (result.succeeded, () => RunningSessions.fromOutput(result.stdout)),
        (result.exitCode == 127 || result.stderr.contains('not found'), () => TmuxMissing(hostName)),
        (_NoServerSign(result.stderr).isShown, () => RunningSessions(const [])),
        (true, () => TmuxProblem(result.stderr.trim())),
      ].firstWhere((reading) => reading.$1).$2();

  String? get problem;
}

class _NoServerSign {
  const _NoServerSign(this.stderr);

  final String stderr;

  bool get isShown => stderr.contains('no server running') || stderr.contains('error connecting to');
}

class _MostRecentlyActiveFirst {
  const _MostRecentlyActiveFirst();

  int compare(TmuxSessionInfo a, TmuxSessionInfo b) =>
      (b.lastActivity?.millisecondsSinceEpoch ?? 0).compareTo(a.lastActivity?.millisecondsSinceEpoch ?? 0);
}

class RunningSessions implements TmuxListing {
  RunningSessions(List<TmuxSessionInfo> sessions)
      : sessions = List.of(sessions)..sort(const _MostRecentlyActiveFirst().compare);

  RunningSessions.fromOutput(String stdout)
      : this(stdout.split('\n').where((line) => line.trim().isNotEmpty).map(TmuxSessionInfo.fromLine).toList());

  final List<TmuxSessionInfo> sessions;

  @override
  String? get problem => null;

  Set<String> get names => sessions.map((s) => s.name).toSet();
}

class TmuxMissing implements TmuxListing {
  TmuxMissing(this.hostName);

  final String hostName;

  @override
  String get problem => "tmux isn't installed on $hostName";
}

class TmuxProblem implements TmuxListing {
  TmuxProblem(this.problem);

  @override
  final String problem;
}
