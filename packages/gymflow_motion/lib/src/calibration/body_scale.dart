import '../math/vec2.dart';

/// Converte pixels em centímetros usando o tronco (ombro→quadril) como
/// régua. O tronco quase não muda de comprimento durante os exercícios,
/// ao contrário de braços e pernas que encurtam em perspectiva.
///
/// Quando o tronco não está no quadro (só pernas ou só braços), usa outro
/// segmento convertido para "tronco equivalente" pelas proporções de
/// Drillis & Contini ([thighRatio], [shankRatio], [upperArmRatio]).
class BodyScale {
  /// Comprimento do segmento ÷ comprimento do tronco.
  static const thighRatio = 0.245 / 0.288,
      shankRatio = 0.246 / 0.288,
      upperArmRatio = 0.186 / 0.288;

  /// Comprimento real do tronco em cm. Pela tabela antropométrica de
  /// Drillis & Contini, ombro→quadril ≈ 0,288 × altura.
  final double torsoCm;

  final int window;
  final _samples = <double>[];

  BodyScale({required this.torsoCm, this.window = 45});

  factory BodyScale.fromHeight(double heightCm) =>
      BodyScale(torsoCm: heightCm * 0.288);

  /// Registra o tronco medido no quadro atual.
  void observe(Vec2 shoulder, Vec2 hip) {
    final px = shoulder.distanceTo(hip);
    if (px <= 0 || px.isNaN) return;
    _samples.add(px);
    if (_samples.length > window) _samples.removeAt(0);
  }

  /// Registra outro segmento ([ratio] = segmento ÷ tronco), para quando o
  /// tronco não aparece.
  void observeSegment(Vec2 a, Vec2 b, double ratio) {
    final px = a.distanceTo(b) / ratio;
    if (px <= 0 || px.isNaN) return;
    _samples.add(px);
    if (_samples.length > window) _samples.removeAt(0);
  }

  bool get ready => _samples.isNotEmpty;

  /// Mediana das últimas medições (robusta a quadros ruins).
  double get torsoPx {
    if (_samples.isEmpty) return double.nan;
    final s = [..._samples]..sort();
    final m = s.length ~/ 2;
    return s.length.isOdd ? s[m] : (s[m - 1] + s[m]) / 2;
  }

  double get cmPerPx => torsoCm / torsoPx;

  double toCm(double px) => px * cmPerPx;

  void reset() => _samples.clear();
}
