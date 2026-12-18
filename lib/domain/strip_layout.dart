class StripLayout {
  StripLayout({required this.screenWidthInDp, required this.keyCount});

  static const smallestKeyInDp = 48.0;

  final double screenWidthInDp;
  final int keyCount;

  bool get scrolls => keyCount * smallestKeyInDp > screenWidthInDp;

  double get keyWidthInDp => scrolls ? smallestKeyInDp : screenWidthInDp / keyCount;

  double get keyHeightInDp => smallestKeyInDp;
}
