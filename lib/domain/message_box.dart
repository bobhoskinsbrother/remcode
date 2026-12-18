class MessageBox {
  static const pauseBeforeEnter = Duration(milliseconds: 150);

  String draft = '';

  bool holdsNothingIn(String text) => text.isEmpty;

  void sent() => draft = '';

  void dismissed(String text) => draft = text;
}
