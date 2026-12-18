class SessionName {
  SessionName(String text) : text = text.trim();

  static final _tmuxSafe = RegExp(r'^[A-Za-z0-9_-]+$');

  final String text;

  bool get isValid => _tmuxSafe.hasMatch(text);

  bool get isEmpty => text.isEmpty;

  @override
  bool operator ==(Object other) => other is SessionName && other.text == text;

  @override
  int get hashCode => text.hashCode;

  @override
  String toString() => text;
}
