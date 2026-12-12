import '../calibration/view_detector.dart';
import '../pose/body_landmark.dart';
import '../pose/pose_frame.dart';
import 'movement_profile.dart';

/// Partes do molde (silhueta de perfil); cada uma acende quando as
/// articulações dela aparecem.
enum GuidePart {
  head([BodyJoint.ear]),
  torso([BodyJoint.shoulder, BodyJoint.hip]),
  upperArm([BodyJoint.shoulder, BodyJoint.elbow]),
  forearm([BodyJoint.elbow, BodyJoint.wrist]),
  thigh([BodyJoint.hip, BodyJoint.knee]),
  shin([BodyJoint.knee, BodyJoint.ankle]),
  foot([BodyJoint.ankle]);

  final List<BodyJoint> joints;
  const GuidePart(this.joints);

  static const upper = [head, torso, upperArm, forearm];
}

/// Itens do "molde" de posição, na ordem em que são cobrados.
enum PositionItem { head, body, distance, view, hold }

/// Situação do posicionamento num quadro.
class PositionStatus {
  /// Item → já está ok?
  final Map<PositionItem, bool> items;

  /// O que a pessoa deve fazer agora.
  final String message;

  /// 0..1 do tempo parado na posição certa.
  final double progress;
  final bool ready;

  /// O molde é do corpo inteiro (pernas no quadro) ou da cintura para cima.
  final bool fullBody;

  /// Partes do molde a mostrar → já encaixada?
  final Map<GuidePart, bool> parts;

  /// Lado do corpo virado para a câmera e o quadro (para desenhar os
  /// pontos encontrados sobre o molde).
  final BodySide side;
  final PoseFrame? frame;

  const PositionStatus({
    this.parts = const {},
    this.side = BodySide.left,
    this.frame,
    required this.items,
    required this.message,
    required this.progress,
    required this.ready,
    required this.fullBody,
  });
}

/// Molde de posicionamento: antes de contar, confere se a pessoa está
/// enquadrada do jeito que o exercício pede e parada por [hold]. Só então
/// libera a análise (assim o começo da série não vira rep falsa).
class PositionGate {
  final MovementProfile profile;
  final Duration hold;

  /// Margem da borda da imagem (fração) dentro da qual as articulações
  /// precisam estar: perto da borda o detector chuta.
  final double edge;
  final double minLikelihood;

  PositionGate(
    this.profile, {
    this.hold = const Duration(milliseconds: 1200),
    this.edge = .04,
    this.minLikelihood = .5,
  });

  bool get fullBody => profile.requiredJoints.any(
    (j) => j == BodyJoint.knee || j == BodyJoint.ankle,
  );

  /// Altura mínima do corpo na imagem (fração): mais longe que isso o
  /// detector perde precisão.
  double get _minHeight => fullBody ? .40 : .22;

  Duration? _since;
  double _front = 0;
  bool _ready = false;

  static const _names = {
    BodyJoint.shoulder: 'ombro',
    BodyJoint.elbow: 'cotovelo',
    BodyJoint.wrist: 'punho',
    BodyJoint.hip: 'quadril',
    BodyJoint.knee: 'joelho',
    BodyJoint.ankle: 'tornozelo',
    BodyJoint.heel: 'calcanhar',
    BodyJoint.footIndex: 'pé',
    BodyJoint.ear: 'cabeça',
  };

  PositionStatus update(PoseFrame f) {
    final w = f.imageWidth, h = f.imageHeight;
    bool inside(Landmark l) =>
        w <= 0 ||
        h <= 0 ||
        (l.x >= w * edge &&
            l.x <= w * (1 - edge) &&
            l.y >= h * edge &&
            l.y <= h * (1 - edge));
    Landmark? ok(BodyLandmark b) {
      final l = f[b];
      return l != null && l.likelihood >= minLikelihood && inside(l) ? l : null;
    }

    // cabeça
    final head = [
      BodyLandmark.nose,
      BodyLandmark.leftEar,
      BodyLandmark.rightEar,
    ].map(ok).whereType<Landmark>().toList();

    // articulações exigidas, no lado que mais aparece
    List<BodyJoint> missingOn(BodySide s) => [
      for (final j in profile.requiredJoints)
        if (ok(j.on(s)) == null) j,
    ];
    final ml = missingOn(BodySide.left), mr = missingOn(BodySide.right);
    final side = ml.length <= mr.length ? BodySide.left : BodySide.right;
    final missing = side == BodySide.left ? ml : mr;

    // tamanho do corpo na imagem
    final pts = [
      ...head,
      for (final j in profile.requiredJoints) ?ok(j.on(side)),
    ];
    var size = 0.0;
    if (pts.length >= 2 && h > 0) {
      final ys = pts.map((p) => p.y);
      size =
          (ys.reduce((a, b) => a > b ? a : b) -
              ys.reduce((a, b) => a < b ? a : b)) /
          h;
    }

    // de frente ou de lado (suavizado)
    final fs = ViewDetector.frontScore(f);
    if (fs != null) _front = _front * .7 + fs * .3;
    final wantSide = profile.view == CameraView.side;

    final items = {
      PositionItem.head: head.isNotEmpty,
      PositionItem.body: missing.isEmpty,
      PositionItem.distance: missing.isEmpty && size >= _minHeight,
      PositionItem.view: head.isNotEmpty && (!wantSide || _front < .5),
      PositionItem.hold: false,
    };
    final allOk = items.entries
        .where((e) => e.key != PositionItem.hold)
        .every((e) => e.value);

    if (!allOk) {
      _since = null;
    } else {
      _since ??= f.timestamp;
    }
    final held = _since == null ? Duration.zero : f.timestamp - _since!;
    final progress = allOk
        ? (held.inMilliseconds / hold.inMilliseconds).clamp(0.0, 1.0)
        : 0.0;
    if (progress >= 1) _ready = true;
    items[PositionItem.hold] = _ready;

    final String message;
    if (f.landmarks.isEmpty) {
      message = fullBody
          ? 'Entre no molde: corpo inteiro, da cabeça aos pés.'
          : 'Entre no molde: da cabeça até a cintura.';
    } else if (!items[PositionItem.head]!) {
      message = 'Afaste-se: a cabeça precisa aparecer.';
    } else if (!items[PositionItem.body]!) {
      final parts = missing.map((j) => _names[j]!).join(', ');
      message = 'Afaste-se ou ajuste a câmera: falta $parts no quadro.';
    } else if (!items[PositionItem.distance]!) {
      message = 'Chegue um pouco mais perto da câmera.';
    } else if (!items[PositionItem.view]!) {
      message = 'Vire de lado para a câmera.';
    } else if (!_ready) {
      message = 'Isso! Fique parado na posição inicial…';
    } else {
      message = 'Pronto! Pode começar.';
    }

    // partes do molde: a cabeça vale com nariz ou orelha
    bool seen(BodyJoint j) =>
        j == BodyJoint.ear ? head.isNotEmpty : ok(j.on(side)) != null;
    final shown = fullBody ? GuidePart.values : GuidePart.upper;
    final parts = {for (final p in shown) p: p.joints.every(seen)};

    return PositionStatus(
      parts: parts,
      side: side,
      frame: f,
      items: items,
      message: message,
      progress: _ready ? 1 : progress,
      ready: _ready,
      fullBody: fullBody,
    );
  }

  void reset() {
    _since = null;
    _front = 0;
    _ready = false;
  }
}
