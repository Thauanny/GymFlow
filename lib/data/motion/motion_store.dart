import 'package:gymflow_motion/gymflow_motion.dart';

import '../storage/key_value_store.dart';

/// Chaves da análise de movimento no armazenamento.
/// `motion_*` são do aluno ativo (modo personal); `coach_motion_*` são do
/// aparelho (limites calibrados pelo personal).
const motionSessionsKey = 'motion_sessions';
const motionHeightKey = 'motion_height';
const motionThresholdsKey = 'coach_motion_thresholds';

/// Máximo de sessões guardadas (as mais antigas saem).
const _maxSessions = 60;

enum MotionSource { live, video }

/// Resumo de uma análise salva. Os quadros de pose ficam num arquivo à
/// parte (só no celular), em [framesFile].
class MotionSession {
  final String id, profileId;
  final String? exerciseId;
  final DateTime date;
  final MotionSource source;
  final int score, reps;
  final Map<String, double> stats;

  /// Dicas mais frequentes da sessão.
  final List<String> cues;

  /// Números de cada rep (para calibração), pela posição da rep (1..n).
  final Map<int, RepFeatures> features;

  /// Marcações do personal, pela posição da rep.
  final Map<int, RepLabel> labels;

  /// Resposta do Gemini (JSON bruto), se já pedida.
  final Map<String, dynamic>? coachFeedback;
  final String? framesFile, videoPath;

  /// Uma cópia do vídeo foi salva na galeria (álbum do app).
  final bool inGallery;

  const MotionSession({
    required this.id,
    required this.profileId,
    required this.date,
    required this.source,
    required this.score,
    required this.reps,
    this.exerciseId,
    this.stats = const {},
    this.cues = const [],
    this.features = const {},
    this.labels = const {},
    this.coachFeedback,
    this.framesFile,
    this.videoPath,
    this.inGallery = false,
  });

  factory MotionSession.fromReport(
    SessionReport r, {
    required String id,
    required MotionSource source,
    String? exerciseId,
    String? framesFile,
    String? videoPath,
    bool inGallery = false,
    DateTime? date,
  }) => MotionSession(
    id: id,
    profileId: r.profile.id,
    exerciseId: exerciseId,
    date: date ?? DateTime.now(),
    source: source,
    score: r.score,
    reps: r.reps.length,
    stats: {
      for (final e in r.stats.entries)
        if (!e.value.isNaN) e.key: e.value,
    },
    cues: r.topCues.take(3).toList(),
    features: {for (final rep in r.reps) rep.index: RepFeatures.of(rep)},
    framesFile: framesFile,
    videoPath: videoPath,
    inGallery: inGallery,
  );

  MovementProfile? get profile => MovementCatalog.standard.profiles[profileId];

  MotionSession copyWith({
    Map<int, RepLabel>? labels,
    Map<String, dynamic>? coachFeedback,
    bool clearVideo = false,
  }) => MotionSession(
    id: id,
    profileId: profileId,
    exerciseId: exerciseId,
    date: date,
    source: source,
    score: score,
    reps: reps,
    stats: stats,
    cues: cues,
    features: features,
    labels: labels ?? this.labels,
    coachFeedback: coachFeedback ?? this.coachFeedback,
    framesFile: framesFile,
    videoPath: clearVideo ? null : videoPath,
    inGallery: inGallery,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'p': profileId,
    if (exerciseId != null) 'x': exerciseId,
    'd': date.toIso8601String(),
    's': source.name,
    'sc': score,
    'r': reps,
    'st': stats,
    'c': cues,
    'f': {for (final e in features.entries) '${e.key}': e.value.toJson()},
    'l': {for (final e in labels.entries) '${e.key}': e.value.toJson()},
    if (coachFeedback != null) 'cf': coachFeedback,
    if (framesFile != null) 'ff': framesFile,
    if (videoPath != null) 'v': videoPath,
    if (inGallery) 'g': true,
  };

  factory MotionSession.fromJson(Map<String, dynamic> j) => MotionSession(
    id: j['id'] as String,
    profileId: j['p'] as String,
    exerciseId: j['x'] as String?,
    date: DateTime.tryParse(j['d'] as String? ?? '') ?? DateTime.now(),
    source: MotionSource.values.asNameMap()[j['s']] ?? MotionSource.video,
    score: (j['sc'] as num? ?? 0).toInt(),
    reps: (j['r'] as num? ?? 0).toInt(),
    stats: {
      for (final e in (j['st'] as Map? ?? const {}).entries)
        e.key as String: (e.value as num).toDouble(),
    },
    cues: List<String>.from(j['c'] as List? ?? const []),
    features: {
      for (final e in (j['f'] as Map? ?? const {}).entries)
        int.parse(e.key as String): RepFeatures.fromJson(
          Map<String, dynamic>.from(e.value as Map),
        ),
    },
    labels: {
      for (final e in (j['l'] as Map? ?? const {}).entries)
        int.parse(e.key as String): RepLabel.fromJson(
          Map<String, dynamic>.from(e.value as Map),
        ),
    },
    coachFeedback: j['cf'] == null
        ? null
        : Map<String, dynamic>.from(j['cf'] as Map),
    framesFile: j['ff'] as String?,
    videoPath: j['v'] as String?,
    inGallery: j['g'] == true,
  );
}

/// Sessões, altura do aluno e limites calibrados.
class MotionStore {
  final KeyValueStore _store;
  MotionStore(this._store);

  List<MotionSession> sessions() =>
      _store.readList(motionSessionsKey, MotionSession.fromJson)
        ..sort((a, b) => b.date.compareTo(a.date));

  MotionSession? byId(String id) =>
      sessions().where((s) => s.id == id).firstOrNull;

  /// Salva (ou substitui) e devolve as sessões que saíram por excesso.
  Future<List<MotionSession>> save(MotionSession s) async {
    final list = [s, ...sessions().where((x) => x.id != s.id)];
    final keep = list.take(_maxSessions).toList();
    await _store.writeList(motionSessionsKey, keep.map((e) => e.toJson()));
    return list.skip(_maxSessions).toList();
  }

  Future<void> delete(String id) => _store.writeList(
    motionSessionsKey,
    sessions().where((s) => s.id != id).map((e) => e.toJson()),
  );

  /// Altura do aluno (cm), usada na escala em cm.
  double get heightCm =>
      double.tryParse(_store.getString(motionHeightKey) ?? '') ?? 170;

  Future<void> setHeightCm(double cm) =>
      _store.setString(motionHeightKey, cm.toStringAsFixed(0));

  /// Limites ajustados: perfil → (verificação → limite).
  Map<String, Map<String, double>> thresholds() => {
    for (final e in _store.readMap(motionThresholdsKey).entries)
      e.key: {
        for (final c in (e.value as Map).entries)
          c.key as String: (c.value as num).toDouble(),
      },
  };

  Future<void> setThreshold(String profileId, String checkId, double v) {
    final all = thresholds();
    (all[profileId] ??= {})[checkId] = v;
    return _store.writeMap(motionThresholdsKey, all);
  }

  Future<void> resetThresholds(String profileId) {
    final all = thresholds()..remove(profileId);
    return _store.writeMap(motionThresholdsKey, all);
  }

  /// Perfil com os limites calibrados aplicados.
  MovementProfile tuned(MovementProfile p) => switch (p) {
    RepProfile() => p.withThresholds(thresholds()[p.id] ?? const {}),
    _ => p,
  };

  /// Todas as reps marcadas (de todas as sessões do espaço atual).
  List<LabeledRep> labeledReps() => [
    for (final s in sessions())
      for (final e in s.labels.entries)
        if (s.features[e.key] != null)
          LabeledRep(s.profileId, s.features[e.key]!, e.value),
  ];
}
