import 'shell_word.dart';

class Folder {
  Folder(String text) : text = text.trim();

  final String text;

  bool get isEmpty => text.isEmpty;

  bool get _isHome => text == '~';

  bool get _isUnderHome => text.startsWith('~/');

  String get _underHome => text.substring(2);

  String get shellWord => [
        (_isHome, () => r'"$HOME"'),
        (_isUnderHome, () => '"\$HOME"/${ShellWord(_underHome).quoted}'),
        (true, () => ShellWord(text).quoted),
      ].firstWhere((form) => form.$1).$2();

  String expandedFor(String home) => [
        (_isHome, () => home),
        (_isUnderHome, () => '$home/$_underHome'),
        (true, () => text),
      ].firstWhere((form) => form.$1).$2();

  @override
  bool operator ==(Object other) => other is Folder && other.text == text;

  @override
  int get hashCode => text.hashCode;

  @override
  String toString() => text;
}
