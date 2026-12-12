import '../../calibration/view_detector.dart';
import '../../pose/pose_frame.dart';
import '../../reps/rep_counter.dart';
import '../live_coach.dart';
import '../movement_profile.dart';
import '../rep_report.dart';
import 'motion_analyzer.dart';

/// Analisador de exercícios por repetição.
class RepAnalyzer extends MotionAnalyzer {
  @override
  final RepProfile profile;
  final double holdSpeed;
  final PoseTracker _tracker;
  late final RepCounter _counter = RepCounter(
    profile.repConfig,
    signalKey: profile.repSignal,
  );
  late final LiveCoach _coach = LiveCoach(profile);
  final _speed = VerticalSpeed();
  final _reports = <RepReport>[];
  double _peak = 0;

  RepAnalyzer(this.profile, {double userHeightCm = 170, this.holdSpeed = 0.04})
    : _tracker = PoseTracker(
        requiredJoints: profile.requiredJoints,
        userHeightCm: userHeightCm,
      );

  bool get _wrongView =>
      profile.view == CameraView.side && _tracker.view == CameraView.front;

  List<RepReport> get reports => List.unmodifiable(_reports);

  @override
  MotionSnapshot process(PoseFrame raw) {
    final body = _tracker.track(raw);
    if (body == null) {
      _speed.lost();
      return _snapshot(raw.timestamp, false, const {});
    }
    final metrics = {for (final m in profile.metrics) m.key: m.compute(body)};
    _speed.update(body.scale.toCm(body.p(profile.speedJoint).y), raw.timestamp);
    if (_counter.phase == profile.concentricPhase &&
        _speed.value.abs() > _peak) {
      _peak = _speed.value.abs();
    }
    final rep = _counter.add(MotionSample(raw.timestamp, metrics));
    RepReport? report;
    if (rep != null) {
      report = _close(rep);
      if (!_wrongView) _coach.repDone(report, raw.timestamp);
    }
    // filmado do ângulo errado (ex.: rosca de frente) os ângulos 2D não
    // representam o movimento: conta a rep, mas não corrige
    final cues = _wrongView
        ? const <String>[]
        : _coach.update(raw.timestamp, _counter.phase, metrics);
    return _snapshot(raw.timestamp, true, metrics, report, cues);
  }

  RepReport _close(RepData rep) {
    final r = RepReport.evaluate(profile, rep, peakConcentricSpeed: _peak);
    _peak = 0;
    _reports.add(r);
    return r;
  }

  MotionSnapshot _snapshot(
    Duration t,
    bool tracking,
    Map<String, double> metrics, [
    RepReport? rep,
    List<String> cues = const [],
  ]) => MotionSnapshot(
    t: t,
    tracking: tracking,
    metrics: metrics,
    side: _tracker.side,
    view: _tracker.view,
    pose: _tracker.lastFrame,
    speed: _speed.value.abs(),
    direction: _speed.direction(holdSpeed),
    phase: _counter.phase,
    reps: _counter.count,
    completedRep: rep,
    liveCues: cues,
  );

  @override
  SessionReport finish({List<MotionSnapshot> timeline = const []}) {
    final last = _counter.flush();
    if (last != null) _close(last);
    return SessionReport(
      profile,
      timeline: timeline,
      reps: List.of(_reports),
      stats: {'reps': _reports.length.toDouble()},
    );
  }

  @override
  void reset() {
    _tracker.reset();
    _counter.reset();
    _speed.reset();
    _coach.reset();
    _reports.clear();
    _peak = 0;
  }
}
