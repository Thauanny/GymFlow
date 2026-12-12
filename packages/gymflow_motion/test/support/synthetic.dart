import 'dart:math' as math;

import 'package:gymflow_motion/gymflow_motion.dart';

/// Gera quadros de pose sintéticos (lado esquerdo visível) para testar a
/// análise sem câmera.
const fps = 30;
const _dt = Duration(microseconds: 1000000 ~/ fps);

double _rad(double deg) => deg * math.pi / 180;

PoseFrame frameOf(Duration t, Map<BodyJoint, Vec2> joints) => PoseFrame(
  timestamp: t,
  imageWidth: 1080,
  imageHeight: 1350,
  landmarks: {
    for (final e in joints.entries)
      e.key.left: Landmark(e.value.x, e.value.y, likelihood: 0.99),
    // a cabeça acompanha o ombro (o detector real precisa dela)
    if (joints[BodyJoint.shoulder] case final sh?)
      BodyLandmark.leftEar: Landmark(sh.x, sh.y - 60, likelihood: 0.99),
  },
);

/// Curva de um ângulo ao longo de várias reps:
/// topo parado → descida → subida, terminando parado no topo.
List<double> angleCurve({
  required int reps,
  required double top,
  required double bottom,
  double holdS = 0.5,
  double downS = 1.2,
  double upS = 0.8,
}) {
  final out = <double>[];
  void hold(double s) => out.addAll(List.filled((s * fps).round(), top));
  void ramp(double from, double to, double s) {
    final n = (s * fps).round();
    for (var i = 1; i <= n; i++) {
      // cosseno: acelera e desacelera como um movimento real
      final k = (1 - math.cos(math.pi * i / n)) / 2;
      out.add(from + (to - from) * k);
    }
  }

  hold(holdS);
  for (var r = 0; r < reps; r++) {
    ramp(top, bottom, downS);
    ramp(bottom, top, upS);
    hold(holdS);
  }
  return out;
}

/// Flexão vista de lado: punho fixo no chão, ombro acima do punho,
/// quadril na linha ombro→tornozelo (+ [sagPx] para baixo).
List<PoseFrame> pushUpFrames(List<double> elbowAngles, {double sagPx = 0}) {
  const arm = 120.0, torso = 200.0;
  const wrist = Vec2(700, 1000), ankle = Vec2(150, 985);
  return [
    for (var i = 0; i < elbowAngles.length; i++)
      () {
        final half = _rad(elbowAngles[i] / 2);
        final shoulder = Vec2(wrist.x, wrist.y - 2 * arm * math.sin(half));
        final mid = (shoulder + wrist) / 2;
        final elbow = Vec2(mid.x - arm * math.cos(half), mid.y);
        final hip =
            shoulder + (ankle - shoulder).normalized * torso + Vec2(0, sagPx);
        return frameOf(_dt * i, {
          BodyJoint.shoulder: shoulder,
          BodyJoint.elbow: elbow,
          BodyJoint.wrist: wrist,
          BodyJoint.hip: hip,
          BodyJoint.knee: (hip + ankle) / 2,
          BodyJoint.ankle: ankle,
          BodyJoint.heel: ankle + const Vec2(-15, 0),
        });
      }(),
  ];
}

/// Agachamento visto de lado (pessoa olhando para +x).
/// Canela inclina para frente 0,3 × (180 − joelho); tronco um pouco mais.
List<PoseFrame> squatFrames(List<double> kneeAngles, {double extraLean = 5}) {
  const seg = 200.0;
  const ankle = Vec2(500, 1200);
  return [
    for (var i = 0; i < kneeAngles.length; i++)
      () {
        final k = kneeAngles[i];
        final shin = _rad((180 - k) * 0.3);
        final knee = ankle + Vec2(math.sin(shin), -math.cos(shin)) * seg;
        // joelho→quadril: (shin + k) graus a partir de "para baixo", para trás
        final thigh = shin + _rad(k);
        final hip = knee + Vec2(-math.sin(thigh), math.cos(thigh)) * seg;
        final lean = shin + _rad(extraLean);
        final shoulder =
            hip + Vec2(math.sin(lean), -math.cos(lean)) * seg * 1.2;
        return frameOf(_dt * i, {
          BodyJoint.shoulder: shoulder,
          BodyJoint.elbow: shoulder + const Vec2(40, 60),
          BodyJoint.wrist: shoulder + const Vec2(80, 10),
          BodyJoint.hip: hip,
          BodyJoint.knee: knee,
          BodyJoint.ankle: ankle,
          BodyJoint.heel: ankle + const Vec2(-30, 5),
        });
      }(),
  ];
}

/// Copia os pontos do lado esquerdo para o direito (de lado, os dois
/// lados quase se sobrepõem) e adiciona nariz/orelha olhando para +x.
PoseFrame bothSides(PoseFrame f) {
  final l = {...f.landmarks};
  for (final j in BodyJoint.values) {
    final v = l[j.left];
    if (v != null) l[j.right] = v;
  }
  final sh = l[BodyLandmark.leftShoulder];
  if (sh != null) {
    l[BodyLandmark.leftEar] = Landmark(sh.x, sh.y - 60, likelihood: 0.99);
    l[BodyLandmark.rightEar] = l[BodyLandmark.leftEar]!;
    l[BodyLandmark.nose] = Landmark(sh.x - 25, sh.y - 55, likelihood: 0.99);
  }
  return f.copyWith(landmarks: l);
}

/// Rosca vista de lado: ombro fixo, braço na vertical; [swingDeg] inclina
/// o tronco e o braço junto com o movimento (roubo).
List<PoseFrame> curlFrames(List<double> elbowAngles, {double swingDeg = 0}) {
  const arm = 140.0;
  const hip = Vec2(500, 900);
  final minA = elbowAngles.reduce(math.min);
  final maxA = elbowAngles.reduce(math.max);
  return [
    for (var i = 0; i < elbowAngles.length; i++)
      () {
        final a = elbowAngles[i];
        // balanço proporcional a quanto o braço já subiu
        final k = maxA == minA ? 0.0 : (maxA - a) / (maxA - minA);
        final lean = _rad(swingDeg * k);
        final shoulder = hip + Vec2(-math.sin(lean), -math.cos(lean)) * 260;
        final elbow = shoulder + Vec2(-math.sin(lean), math.cos(lean)) * arm;
        // antebraço sobe para frente (+x)
        final fa = _rad(180 - a) - lean;
        final wrist = elbow + Vec2(math.sin(fa), math.cos(fa)) * arm;
        return frameOf(_dt * i, {
          BodyJoint.shoulder: shoulder,
          BodyJoint.elbow: elbow,
          BodyJoint.wrist: wrist,
          BodyJoint.hip: hip,
          BodyJoint.knee: hip + const Vec2(0, 220),
          BodyJoint.ankle: hip + const Vec2(0, 440),
        });
      }(),
  ];
}

/// Hip thrust visto de lado: ombro e joelho fixos na mesma altura; o
/// quadril sobe e desce entre eles (ângulo do quadril = [hipAngles]).
List<PoseFrame> hipThrustFrames(List<double> hipAngles) {
  const shoulder = Vec2(200, 600), knee = Vec2(600, 600);
  return [
    for (var i = 0; i < hipAngles.length; i++)
      () {
        final d = 200 / math.tan(_rad(hipAngles[i] / 2));
        return frameOf(_dt * i, {
          BodyJoint.shoulder: shoulder,
          BodyJoint.hip: Vec2(400, 600 + d),
          BodyJoint.knee: knee,
          BodyJoint.ankle: knee + const Vec2(0, 200),
        });
      }(),
  ];
}

/// Marcha vista de lado (esteira, olhando para +x), dois lados visíveis.
/// [cadence] em passos/min; [peakKneeFlex] no balanço.
List<PoseFrame> gaitFrames({
  required double cadence,
  double seconds = 10,
  double thighAmpDeg = 25,
  double peakKneeFlex = 60,
}) {
  const seg = 220.0;
  const hip = Vec2(500, 600);
  final w = 2 * math.pi * cadence / 2 / 60; // um ciclo = 2 passos
  final n = (seconds * fps).round();
  final out = <PoseFrame>[];
  for (var i = 0; i < n; i++) {
    final t = i / fps;
    final lm = <BodyLandmark, Landmark>{};
    void leg(BodySide s, double phase) {
      final th = _rad(thighAmpDeg) * math.sin(w * t + phase);
      // flexão alta só no balanço (perna indo para frente)
      final c = math.max(0.0, math.cos(w * t + phase));
      final kf = _rad(5 + (peakKneeFlex - 5) * c * c);
      final knee = hip + Vec2(math.sin(th), math.cos(th)) * seg;
      final ankle = knee + Vec2(math.sin(th - kf), math.cos(th - kf)) * seg;
      for (final (j, p) in [
        (BodyJoint.hip, hip),
        (BodyJoint.knee, knee),
        (BodyJoint.ankle, ankle),
      ]) {
        lm[j.on(s)] = Landmark(p.x, p.y, likelihood: 0.95);
      }
    }

    leg(BodySide.left, 0);
    leg(BodySide.right, math.pi);
    const sh = Vec2(500, 350);
    lm[BodyLandmark.leftShoulder] = const Landmark(500, 350, likelihood: .99);
    lm[BodyLandmark.rightShoulder] = const Landmark(500, 350, likelihood: .9);
    lm[BodyLandmark.leftEar] = Landmark(sh.x, sh.y - 60, likelihood: .99);
    lm[BodyLandmark.nose] = Landmark(sh.x - 25, sh.y - 55, likelihood: .99);
    out.add(
      PoseFrame(
        timestamp: _dt * i,
        imageWidth: 1080,
        imageHeight: 1350,
        landmarks: lm,
      ),
    );
  }
  return out;
}
