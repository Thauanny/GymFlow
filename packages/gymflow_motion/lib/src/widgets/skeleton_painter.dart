import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../analysis/analyzers/motion_analyzer.dart';
import '../analysis/movement_profile.dart';
import '../pose/body_landmark.dart';
import '../pose/pose_frame.dart';

/// Cores do desenho sobre a imagem.
class SkeletonStyle {
  final Color good, bad, joint, faint, label, labelText;
  final double stroke;

  const SkeletonStyle({
    this.good = const Color(0xFF3DDC84),
    this.bad = const Color(0xFFFF5A5F),
    this.joint = Colors.white,
    this.faint = const Color(0x66FFFFFF),
    this.label = const Color(0xE6F5F2EC),
    this.labelText = const Color(0xFF2B2B2B),
    this.stroke = 4,
  });
}

/// Desenha o esqueleto do lado visível sobre a imagem (câmera ou vídeo),
/// verde quando a técnica está ok e vermelho quando há dica ativa, com o
/// ângulo da articulação principal e a velocidade.
///
/// Coloque num [CustomPaint] com o mesmo tamanho/proporção da imagem.
class SkeletonPainter extends CustomPainter {
  final MotionSnapshot? snapshot;
  final MovementProfile profile;
  final SkeletonStyle style;

  /// Espelhar horizontalmente (câmera frontal).
  final bool mirror;

  /// Força a cor "erro" (ex.: na revisão, rep reprovada).
  final bool? highlightBad;

  SkeletonPainter({
    required this.snapshot,
    required this.profile,
    this.style = const SkeletonStyle(),
    this.mirror = false,
    this.highlightBad,
  });

  static const _chain = [
    [BodyJoint.ear, BodyJoint.shoulder],
    [BodyJoint.shoulder, BodyJoint.elbow, BodyJoint.wrist],
    [BodyJoint.shoulder, BodyJoint.hip, BodyJoint.knee, BodyJoint.ankle],
    [BodyJoint.ankle, BodyJoint.heel, BodyJoint.footIndex, BodyJoint.ankle],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final s = snapshot;
    final f = s?.pose;
    // sem rastreio confiável os pontos são chute do detector: não desenha
    if (s == null || f == null || f.imageWidth == 0 || !s.tracking) return;
    final sx = size.width / f.imageWidth, sy = size.height / f.imageHeight;
    Offset? at(BodyJoint j, BodySide side) {
      final l = f[j.on(side)];
      // mesmo corte do rastreio: abaixo disso o ponto costuma ser chute
      if (l == null || l.likelihood < 0.5) return null;
      final x = l.x * sx;
      return Offset(mirror ? size.width - x : x, l.y * sy);
    }

    final bad = highlightBad ?? s.liveCues.isNotEmpty;
    final main = bad ? style.bad : style.good;
    final other = s.side == BodySide.left ? BodySide.right : BodySide.left;

    // lado de trás, discreto (importante para afundo e marcha)
    _drawChains(canvas, (j) => at(j, other), style.faint, style.stroke * .6);
    _drawChains(canvas, (j) => at(j, s.side), main, style.stroke);

    // cabeça: círculo na orelha, do tamanho proporcional ao pescoço
    final ear = at(BodyJoint.ear, s.side), sh = at(BodyJoint.shoulder, s.side);
    if (ear != null && sh != null) {
      canvas.drawCircle(
        ear,
        ((ear - sh).distance * .55).clamp(10.0, 80.0),
        Paint()
          ..color = main
          ..style = PaintingStyle.stroke
          ..strokeWidth = style.stroke * .75,
      );
    }

    final dot = Paint()..color = style.joint;
    final ring = Paint()
      ..color = main
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;
    for (final j in BodyJoint.values) {
      final p = at(j, s.side);
      if (p == null || j == BodyJoint.footIndex || j == BodyJoint.heel) {
        continue;
      }
      canvas
        ..drawCircle(p, 6, dot)
        ..drawCircle(p, 6, ring);
    }

    _angleArc(canvas, at, s, main);
    _speedPill(canvas, size, at(BodyJoint.shoulder, s.side), s);
  }

  void _drawChains(
    Canvas canvas,
    Offset? Function(BodyJoint) at,
    Color color,
    double width,
  ) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (final chain in _chain) {
      for (var i = 1; i < chain.length; i++) {
        final a = at(chain[i - 1]), b = at(chain[i]);
        if (a != null && b != null) canvas.drawLine(a, b, paint);
      }
    }
  }

  /// Arco e valor no vértice da métrica principal (sinal da rep).
  void _angleArc(
    Canvas canvas,
    Offset? Function(BodyJoint, BodySide) at,
    MotionSnapshot s,
    Color color,
  ) {
    final p = profile;
    if (p is! RepProfile) return;
    final vertex = switch (p.repSignal) {
      'elbow' => (BodyJoint.shoulder, BodyJoint.elbow, BodyJoint.wrist),
      'knee' || 'frontKnee' => (BodyJoint.hip, BodyJoint.knee, BodyJoint.ankle),
      'hip' => (BodyJoint.shoulder, BodyJoint.hip, BodyJoint.knee),
      _ => null,
    };
    final value = s.metrics[p.repSignal];
    if (vertex == null || value == null || value.isNaN) return;
    final a = at(vertex.$1, s.side),
        b = at(vertex.$2, s.side),
        c = at(vertex.$3, s.side);
    if (a == null || b == null || c == null) return;
    final a1 = math.atan2(a.dy - b.dy, a.dx - b.dx);
    final a2 = math.atan2(c.dy - b.dy, c.dx - b.dx);
    var sweep = a2 - a1;
    if (sweep > math.pi) sweep -= 2 * math.pi;
    if (sweep < -math.pi) sweep += 2 * math.pi;
    canvas.drawArc(
      Rect.fromCircle(center: b, radius: 26),
      a1,
      sweep,
      false,
      Paint()
        ..color = color.withValues(alpha: .9)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    _label(canvas, '${value.round()}°', b + const Offset(30, -14));
  }

  void _speedPill(Canvas canvas, Size size, Offset? near, MotionSnapshot s) {
    final p = profile;
    if (near == null || p is! RepProfile) return;
    final dir = switch (s.direction) {
      MoveDirection.down => 'DESCE',
      MoveDirection.up => 'SOBE',
      MoveDirection.hold => 'PARADO',
    };
    _label(
      canvas,
      '${s.speed.toStringAsFixed(2)} m/s · $dir',
      near + const Offset(-70, -64),
    );
  }

  void _label(Canvas canvas, String text, Offset at) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: style.labelText,
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final r = RRect.fromRectAndRadius(
      Rect.fromLTWH(at.dx, at.dy, tp.width + 16, tp.height + 8),
      const Radius.circular(14),
    );
    canvas.drawRRect(r, Paint()..color = style.label);
    tp.paint(canvas, at + const Offset(8, 4));
  }

  @override
  bool shouldRepaint(SkeletonPainter old) =>
      old.snapshot != snapshot ||
      old.mirror != mirror ||
      old.highlightBad != highlightBad;
}

/// Desenho do esqueleto pronto para empilhar sobre a imagem.
class SkeletonOverlay extends StatelessWidget {
  final MotionSnapshot? snapshot;
  final MovementProfile profile;
  final bool mirror;
  final bool? highlightBad;
  final SkeletonStyle style;

  const SkeletonOverlay({
    required this.snapshot,
    required this.profile,
    this.mirror = false,
    this.highlightBad,
    this.style = const SkeletonStyle(),
    super.key,
  });

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: SkeletonPainter(
      snapshot: snapshot,
      profile: profile,
      mirror: mirror,
      highlightBad: highlightBad,
      style: style,
    ),
    size: Size.infinite,
  );
}

/// Proporção (largura/altura) da imagem de um quadro.
double frameAspect(PoseFrame? f, {double fallback = 9 / 16}) =>
    f == null || f.imageHeight == 0 ? fallback : f.imageWidth / f.imageHeight;
