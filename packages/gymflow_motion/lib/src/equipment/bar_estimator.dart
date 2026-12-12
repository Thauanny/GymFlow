import '../math/vec2.dart';

/// O detector de pose não tem um ponto para a barra. Estimamos a barra
/// na palma da mão: um pouco além do punho, na direção do antebraço.
///
/// [handFraction] é a distância além do punho como fração do antebraço.
/// O centro da palma fica a ~0,3 do comprimento do antebraço
/// (antebraço ≈ 0,146 × altura, meia mão ≈ 0,05 × altura).
Vec2 estimateBar(Vec2 elbow, Vec2 wrist, {double handFraction = 0.3}) {
  final forearm = wrist - elbow;
  return wrist + forearm * handFraction;
}
