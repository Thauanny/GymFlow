import 'dart:math' as math;

/// Ponto/vetor 2D em pixels da imagem (y cresce para baixo).
class Vec2 {
  final double x, y;
  const Vec2(this.x, this.y);

  static const zero = Vec2(0, 0);

  Vec2 operator +(Vec2 o) => Vec2(x + o.x, y + o.y);
  Vec2 operator -(Vec2 o) => Vec2(x - o.x, y - o.y);
  Vec2 operator *(double k) => Vec2(x * k, y * k);
  Vec2 operator /(double k) => Vec2(x / k, y / k);

  double get length => math.sqrt(x * x + y * y);
  double distanceTo(Vec2 o) => (this - o).length;
  double dot(Vec2 o) => x * o.x + y * o.y;

  /// Produto vetorial 2D (componente z).
  double cross(Vec2 o) => x * o.y - y * o.x;

  Vec2 get normalized {
    final l = length;
    return l == 0 ? Vec2.zero : this / l;
  }

  @override
  bool operator ==(Object other) =>
      other is Vec2 && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(x, y);

  @override
  String toString() => 'Vec2(${x.toStringAsFixed(1)}, ${y.toStringAsFixed(1)})';
}
