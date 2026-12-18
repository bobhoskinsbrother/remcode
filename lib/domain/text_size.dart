class TextSize {
  TextSize(double points) : points = points.clamp(smallest, largest);

  TextSize.standard() : this(13);

  static const smallest = 8.0;
  static const largest = 24.0;

  final double points;

  TextSize pinched(double scale) => TextSize(points * scale);

  @override
  bool operator ==(Object other) => other is TextSize && other.points == points;

  @override
  int get hashCode => points.hashCode;
}
