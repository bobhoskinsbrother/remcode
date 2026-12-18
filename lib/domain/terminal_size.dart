class TerminalSize {
  const TerminalSize({required this.columns, required this.rows});

  final int columns;
  final int rows;

  @override
  bool operator ==(Object other) => other is TerminalSize && other.columns == columns && other.rows == rows;

  @override
  int get hashCode => Object.hash(columns, rows);

  @override
  String toString() => '${columns}x$rows';
}
