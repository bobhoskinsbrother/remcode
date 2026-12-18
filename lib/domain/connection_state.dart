sealed class ConnectionState {
  const ConnectionState(this.label);

  final String label;

  bool get showsOnTerminalWithoutTitleBar => true;
}

class Connected extends ConnectionState {
  const Connected() : super('connected');

  @override
  bool get showsOnTerminalWithoutTitleBar => false;
}

class Reconnecting extends ConnectionState {
  const Reconnecting() : super('reconnecting');
}

class CannotReach extends ConnectionState {
  const CannotReach() : super("can't reach");
}
