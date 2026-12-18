import 'connection_state.dart';

enum Orientation { portrait, landscape }

class TitleBar {
  const TitleBar({required this.orientation, required this.sessionName, required this.hostName, required this.state});

  final Orientation orientation;
  final String sessionName;
  final String hostName;
  final ConnectionState state;

  bool get isShown => orientation == Orientation.portrait;

  bool get showsStateOverTerminal => !isShown && state.showsOnTerminalWithoutTitleBar;

  List<String> get text => [sessionName, hostName, state.label];
}
