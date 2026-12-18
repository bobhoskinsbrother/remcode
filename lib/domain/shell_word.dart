class ShellWord {
  const ShellWord(this.text);

  final String text;

  String get quoted => "'${text.replaceAll("'", r"'\''")}'";
}
