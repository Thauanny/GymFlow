import '../../pose/pose_frame.dart';
import '../../reps/rep_counter.dart';
import '../form_check.dart';
import '../movement_profile.dart';
import 'motion_analyzer.dart';

/// Analisador de isométricos (prancha): tempo na posição, tempo com a
/// técnica correta e dicas ao vivo quando uma regra é violada por mais
/// de [cueDelay].
class HoldAnalyzer extends MotionAnalyzer {
  @override
  final HoldProfile profile;
  final Duration cueDelay;
  final PoseTracker _tracker;

  final _samples = <MotionSample>[];
  final _violatingSince = <String, Duration>{};
  Duration? _lastT;
  double _hold = 0, _good = 0;

  HoldAnalyzer(
    this.profile, {
    double userHeightCm = 170,
    this.cueDelay = const Duration(milliseconds: 600),
  }) : _tracker = PoseTracker(
         requiredJoints: profile.requiredJoints,
         userHeightCm: userHeightCm,
       );

  @override
  MotionSnapshot process(PoseFrame raw) {
    final t = raw.timestamp;
    final dt = _lastT == null ? 0.0 : (t - _lastT!).inMicroseconds / 1e6;
    _lastT = t;
    final body = _tracker.track(raw);
    if (body == null) return _snapshot(t, false, const {}, false, const []);

    final metrics = {for (final m in profile.metrics) m.key: m.compute(body)};
    final inPos = profile.inPosition(body);
    final cues = <String>[];
    if (inPos) {
      _samples.add(MotionSample(t, metrics));
      _hold += dt;
      var good = true;
      for (final c in profile.checks) {
        final cue = c.cueFor(metrics[c.metric] ?? double.nan);
        if (cue == null) {
          _violatingSince.remove(c.id);
          continue;
        }
        good = false;
        final since = _violatingSince.putIfAbsent(c.id, () => t);
        if (t - since >= cueDelay) cues.add(cue);
      }
      if (good) _good += dt;
    } else {
      _violatingSince.clear();
    }
    return _snapshot(t, true, metrics, inPos, cues);
  }

  MotionSnapshot _snapshot(
    Duration t,
    bool tracking,
    Map<String, double> metrics,
    bool inPos,
    List<String> cues,
  ) => MotionSnapshot(
    t: t,
    tracking: tracking,
    metrics: metrics,
    side: _tracker.side,
    view: _tracker.view,
    pose: _tracker.lastFrame,
    inPosition: inPos,
    holdSeconds: _hold,
    goodSeconds: _good,
    liveCues: cues,
  );

  @override
  SessionReport finish({List<MotionSnapshot> timeline = const []}) {
    final results = <CheckResult>[];
    if (_samples.length >= 2) {
      // a sessão toda como uma "rep" para reaproveitar as faixas
      final all = RepData(index: 1, samples: _samples, turnIndex: 0);
      results.addAll(profile.checks.map((c) => c.evaluate(all)));
    }
    return SessionReport(
      profile,
      timeline: timeline,
      results: results,
      stats: {
        'tempo_s': _hold,
        'tempo_bom_s': _good,
        'pct_bom': _hold == 0 ? 0 : _good / _hold * 100,
      },
    );
  }

  @override
  void reset() {
    _tracker.reset();
    _samples.clear();
    _violatingSince.clear();
    _lastT = null;
    _hold = _good = 0;
  }
}
