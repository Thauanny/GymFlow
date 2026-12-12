import 'dart:math' as math;

import '../pose/body_landmark.dart';
import '../pose/pose_frame.dart';

/// De onde a câmera vê a pessoa.
enum CameraView { side, front }

/// Escolhe o lado do corpo mais visível (o mais próximo da câmera) e
/// estima se a filmagem é de lado ou de frente. Decide nos primeiros
/// quadros e depois só troca se o outro lado ficar claramente mais
/// visível por um tempo (o esqueleto não "pula", mas também não fica
/// preso no braço escondido se a primeira escolha foi errada).
class ViewDetector {
  final int framesToLock;
  int _seen = 0;
  double _left = 0, _right = 0;
  BodySide? _locked;

  ViewDetector({this.framesToLock = 10});

  static const _sideJoints = [
    BodyJoint.shoulder,
    BodyJoint.elbow,
    BodyJoint.wrist,
    BodyJoint.hip,
    BodyJoint.knee,
    BodyJoint.ankle,
  ];

  /// Média móvel de "está de frente" (0 = de lado, 1 = de frente).
  double _front = 0;
  bool _hasView = false;

  void observe(PoseFrame f) {
    if (f.landmarks.isEmpty) return; // quadro sem pessoa
    final front = frontScore(f);
    if (front != null) {
      _front = _hasView ? _front * .85 + front * .15 : front;
      _hasView = true;
    }
    // A "probabilidade" do ML Kit é de estar no quadro, não de estar
    // visível: o braço escondido atrás do corpo também vem alto. O que
    // decide de verdade é para onde a pessoa olha: virada para a direita
    // da imagem, o lado direito dela está voltado para a câmera.
    final facing = facingScore(f);
    final double diff; // >0: lado direito mais perto da câmera
    final double l, r;
    if (facing != null) {
      diff = facing > 0 ? 1 : -1;
      // voto forte: vale mais que a soma das probabilidades de um quadro
      final vote = _sideJoints.length * 2.0;
      l = facing > 0 ? 0 : vote;
      r = facing > 0 ? vote : 0;
    } else {
      var sl = 0.0, sr = 0.0;
      for (final j in _sideJoints) {
        sl += f.likelihoodOf(j.left);
        sr += f.likelihoodOf(j.right);
      }
      l = sl;
      r = sr;
      diff = (r - l) / _sideJoints.length;
    }
    _lead = _lead * .8 + diff * .2;
    final locked = _locked;
    if (locked == null) {
      _left += l;
      _right += r;
      if (++_seen >= framesToLock) _locked = side;
      return;
    }
    final otherBetter = locked == BodySide.left ? _lead > .15 : _lead < -.15;
    _against = otherBetter ? _against + 1 : 0;
    if (_against >= switchAfter) {
      _locked = locked == BodySide.left ? BodySide.right : BodySide.left;
      _against = 0;
    }
  }

  /// Quadros seguidos com o outro lado mais visível antes de trocar.
  final int switchAfter = 15;
  double _lead = 0;
  int _against = 0;

  /// Para onde a pessoa olha na imagem: >0 direita, <0 esquerda, null de
  /// frente ou sem rosto. Compara o nariz com o meio das orelhas (de lado
  /// o nariz fica bem à frente delas), em escala do pescoço.
  static double? facingScore(PoseFrame f) {
    Landmark? at(BodyLandmark l) => f.likelihoodOf(l) >= .5 ? f[l] : null;
    final n = at(BodyLandmark.nose);
    final le = at(BodyLandmark.leftEar), re = at(BodyLandmark.rightEar);
    if (n == null || (le == null && re == null)) return null;
    final ex = le != null && re != null ? (le.x + re.x) / 2 : (le ?? re)!.x;
    final ey = le != null && re != null ? (le.y + re.y) / 2 : (le ?? re)!.y;
    final ls = at(BodyLandmark.leftShoulder),
        rs = at(BodyLandmark.rightShoulder);
    final sh = ls ?? rs;
    // escala: distância orelha–ombro (pescoço); sem ombro, nariz–orelha
    final scale = sh != null
        ? ((sh.x - ex) * (sh.x - ex) + (sh.y - ey) * (sh.y - ey))
        : ((n.x - ex) * (n.x - ex) + (n.y - ey) * (n.y - ey)) * 4;
    if (scale <= 0) return null;
    final v = (n.x - ex) / math.sqrt(scale);
    return v.abs() < .15 ? null : v;
  }

  /// 1 = de frente, 0 = de lado, null = sem como saber neste quadro.
  /// De frente os ombros aparecem afastados (largura ≈ 0,8 do tronco ou
  /// mais) e o nariz fica entre as duas orelhas; de lado os ombros quase
  /// se sobrepõem e o nariz passa para fora das orelhas.
  static double? frontScore(PoseFrame f) {
    Landmark? at(BodyLandmark l) => f.likelihoodOf(l) >= .5 ? f[l] : null;
    final ls = at(BodyLandmark.leftShoulder);
    final rs = at(BodyLandmark.rightShoulder);
    final lh = at(BodyLandmark.leftHip) ?? at(BodyLandmark.rightHip);
    if (ls != null && rs != null && lh != null) {
      final torso = ls.xy.distanceTo(lh.xy);
      if (torso > 0) return ls.xy.distanceTo(rs.xy) / torso > .45 ? 1 : 0;
    }
    final le = at(BodyLandmark.leftEar), re = at(BodyLandmark.rightEar);
    final n = at(BodyLandmark.nose);
    if (le != null && re != null && n != null) {
      final lo = le.x < re.x ? le.x : re.x, hi = le.x < re.x ? re.x : le.x;
      final margin = (hi - lo) * .15;
      return n.x > lo + margin && n.x < hi - margin ? 1 : 0;
    }
    // de lado a orelha de trás some
    if (n != null && (le == null) != (re == null)) return 0;
    return null;
  }

  BodySide get side =>
      _locked ?? (_left >= _right ? BodySide.left : BodySide.right);

  bool get locked => _locked != null;

  CameraView get view =>
      _hasView && _front > .5 ? CameraView.front : CameraView.side;

  void reset() {
    _seen = 0;
    _left = _right = _front = 0;
    _hasView = false;
    _lead = 0;
    _against = 0;
    _locked = null;
  }
}
