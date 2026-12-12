import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:gymflow/data/motion/motion_store.dart';
import 'package:gymflow/data/storage/key_value_store.dart';
import 'package:gymflow/state/motion/motion_cubit.dart';
import 'package:gymflow/state/motion/motion_live_cubit.dart';
import 'package:gymflow/state/motion/motion_ports.dart';
import 'package:gymflow/state/motion/motion_result_cubit.dart';
import 'package:gymflow/state/motion/motion_video_cubit.dart';
import 'package:gymflow/state/motion/rep_label_cubit.dart';
import 'package:gymflow_motion/gymflow_motion.dart';

import '../../packages/gymflow_motion/test/support/synthetic.dart';

class MemoryFrames implements MotionFrameStore {
  final files = <String, List<PoseFrame>>{};
  @override
  Future<String> save(String id, List<PoseFrame> f) async {
    files['$id.json'] = f;
    return '$id.json';
  }

  @override
  Future<List<PoseFrame>?> load(String name) async => files[name];
  @override
  Future<void> delete(String name) async => files.remove(name);
}

class FakeCamera implements LivePoseSource {
  final ctrl = StreamController<PoseFrame>.broadcast();
  String? failWith;
  bool? lastFront, disposed;

  @override
  Future<void> start({required bool front}) async {
    lastFront = front;
    if (failWith != null) throw MotionSourceError(failWith!);
  }

  @override
  Stream<PoseFrame> get frames => ctrl.stream;
  @override
  bool get mirrored => lastFront ?? false;
  @override
  Future<void> get ready => Future.value();
  @override
  Future<String?> stopRecording() async => null;
  @override
  Future<void> dispose() async => disposed = true;
}

class FakeReader implements VideoPoseReader {
  final List<PoseFrame> frames;
  bool cancelled = false;
  FakeReader(this.frames);

  @override
  Future<List<PoseFrame>> extract(
    String path, {
    void Function(double progress)? onProgress,
    Duration? maxDuration,
  }) async {
    onProgress?.call(.5);
    onProgress?.call(1);
    return frames;
  }

  @override
  void cancel() => cancelled = true;
}

class FakeVideos implements MotionVideoStore {
  final kept = <String>{};
  final gallery = <String>[];
  @override
  Future<String?> keep(String tempPath, String id) async {
    final p = 'videos/$id.mp4';
    kept.add(p);
    return p;
  }

  @override
  Future<bool> toGallery(String path) async {
    gallery.add(path);
    return true;
  }

  @override
  Future<void> delete(String path) async => kept.remove(path);
}

List<PoseFrame> twoPushUps() =>
    pushUpFrames(angleCurve(reps: 2, top: 172, bottom: 70), sagPx: 45);

/// A pessoa primeiro se encaixa no molde (1,5 s parada na posição inicial)
/// e só então faz as reps.
List<PoseFrame> positioned(List<PoseFrame> reps) {
  const lead = Duration(milliseconds: 1500);
  final first = reps.first;
  return [
    for (var ms = 0; ms < lead.inMilliseconds; ms += 33)
      first.copyWith(timestamp: Duration(milliseconds: ms)),
    for (final f in reps) f.copyWith(timestamp: f.timestamp + lead),
  ];
}

void main() {
  late MemoryFrames files;
  late MotionCubit motion;

  setUp(() {
    files = MemoryFrames();
    motion = MotionCubit(MotionStore(MemoryStore()), files);
  });
  tearDown(() => motion.close());

  group('MotionCubit', () {
    test('vídeo da série: guarda no app, copia na galeria e apaga', () async {
      final videos = FakeVideos();
      final m = MotionCubit(MotionStore(MemoryStore()), files, videos: videos);
      final frames = twoPushUps();
      final s = await m.record(
        report: pushUpProfile.createAnalyzer().analyzeAll(frames),
        frames: frames,
        source: MotionSource.live,
        recordedVideo: '/tmp/cam.mp4',
      );
      expect(s.videoPath, 'videos/${s.id}.mp4');
      expect(s.inGallery, isTrue);
      expect(videos.gallery, [s.videoPath]);

      final after = await m.deleteVideo(s);
      expect(after.videoPath, isNull);
      expect(videos.kept, isEmpty);
      expect(m.state.sessions.single.videoPath, isNull);
      await m.close();
    });

    test('altura fora da faixa é recusada', () async {
      expect(await motion.setHeight(50), isFalse);
      expect(await motion.setHeight(182), isTrue);
      expect(motion.state.heightCm, 182);
    });

    test('grava, lista, carrega quadros e apaga com o arquivo', () async {
      final frames = twoPushUps();
      final report = pushUpProfile.createAnalyzer().analyzeAll(frames);
      final s = await motion.record(
        report: report,
        frames: frames,
        source: MotionSource.video,
      );
      expect(motion.state.sessions.single.id, s.id);
      expect(await motion.framesOf(s), hasLength(frames.length));

      await motion.delete(s);
      expect(motion.state.sessions, isEmpty);
      expect(files.files, isEmpty);
    });

    test('limites ajustados entram no perfil e voltam ao padrão', () async {
      await motion.setThreshold('push_up', 'depth', 100);
      final tuned = motion.tuned(pushUpProfile) as RepProfile;
      expect(tuned.checks.firstWhere((c) => c.id == 'depth').threshold, 100);
      expect(motion.state.thresholds['push_up'], {'depth': 100});
      await motion.resetThresholds('push_up');
      expect(motion.state.thresholds, isEmpty);
    });
  });

  group('MotionLiveCubit', () {
    test('conta reps ao vivo e salva a sessão ao encerrar', () async {
      final cam = FakeCamera();
      final live = MotionLiveCubit(
        source: cam,
        profile: pushUpProfile,
        library: motion,
      );
      await live.start();
      expect(live.state.status, LiveStatus.running);

      for (final f in positioned(twoPushUps())) {
        cam.ctrl.add(f);
      }
      await pumpEventQueue();
      expect(live.state.armed, isTrue);
      expect(live.state.repMarks, hasLength(greaterThanOrEqualTo(1)));
      expect(live.state.curve, isNotEmpty);
      expect(live.state.lastRep, isNotNull);

      await live.finish();
      expect(live.state.status, LiveStatus.finished);
      expect(live.state.session!.reps, 2);
      expect(motion.state.sessions, hasLength(1));

      await live.close();
      expect(cam.disposed, isTrue);
    });

    test('sem movimento é descartada; erro da câmera vira mensagem', () async {
      final live = MotionLiveCubit(
        source: FakeCamera(),
        profile: pushUpProfile,
        library: motion,
      );
      await live.start();
      await live.finish();
      expect(live.state.status, LiveStatus.discarded);
      expect(motion.state.sessions, isEmpty);
      await live.close();

      final cam = FakeCamera()..failWith = 'sem permissão';
      final broken = MotionLiveCubit(
        source: cam,
        profile: pushUpProfile,
        library: motion,
      );
      await broken.start();
      expect(broken.state.status, LiveStatus.failed);
      expect(broken.state.error, 'sem permissão');
      await broken.switchCamera();
      expect(cam.lastFront, isTrue);
      await broken.close();
    });
  });

  group('MotionVideoCubit', () {
    test('analisa o vídeo e salva', () async {
      final video = MotionVideoCubit(
        reader: FakeReader(twoPushUps()),
        profile: pushUpProfile,
        library: motion,
        videoPath: '/v.mp4',
      );
      await video.run();
      expect(video.state.done, isTrue);
      expect(video.state.session!.videoPath, '/v.mp4');
      expect(motion.state.sessions, hasLength(1));
      final reader = FakeReader(const []);
      final empty = MotionVideoCubit(
        reader: reader,
        profile: pushUpProfile,
        library: motion,
        videoPath: '/x.mp4',
      );
      await empty.run();
      expect(empty.state.error, contains('Não encontrei uma pessoa'));
      await empty.close();
      expect(reader.cancelled, isTrue);
      await video.close();
    });
  });

  group('MotionResultCubit', () {
    Future<MotionResultCubit> result(CoachReview? review) async {
      final frames = twoPushUps();
      final s = await motion.record(
        report: pushUpProfile.createAnalyzer().analyzeAll(frames),
        frames: frames,
        source: MotionSource.live,
      );
      return MotionResultCubit(
        profile: pushUpProfile,
        frames: frames,
        session: s,
        library: motion,
        coach: () => review,
      );
    }

    test('posição sincroniza snapshot e rep atual', () async {
      final r = await result(null);
      final rep = r.report.reps.last;
      r.tick(rep.rep.turnAt, playing: true);
      expect(r.state.playing, isTrue);
      expect(r.repNow?.index, rep.index);
      expect(r.snapshot!.t, greaterThanOrEqualTo(rep.rep.turnAt));
      r.tick(const Duration(hours: 1));
      expect(r.progress, 1);
      await r.close();
    });

    test('personal IA: sem Gemini avisa; com Gemini salva na sessão', () async {
      final off = await result(null);
      await off.askCoach();
      expect(off.state.coachError, contains('Ative o Gemini'));
      await off.close();

      final on = await result(
        (_) async => {
          'veredito': 'ajustar',
          'resumo': 'Quadril caindo.',
          'prioridades': [
            {
              'problema': 'Quadril',
              'dica': 'Contraia o abdômen',
              'reps': [1],
            },
          ],
          'pontos_positivos': <String>[],
        },
      );
      await on.askCoach();
      expect(on.state.coachError, isNull);
      expect(on.state.coach?.verdict, CoachVerdict.adjust);
      expect(motion.state.sessions.first.coachFeedback, isNotNull);
      await on.close();
    });

    test('marcação do personal vai para a sessão salva', () async {
      final r = await result(null);
      await r.label(1, const RepLabel.correct());
      expect(r.state.session.labels[1]!.verdict, RepVerdict.correct);
      expect(motion.state.labeled, hasLength(1));
      await r.close();
    });
  });

  test('RepLabelCubit sugere os erros reprovados ao marcar errada', () {
    final c = RepLabelCubit(failed: {'hip_sag'});
    expect(c.build(''), isNull);
    c.setVerdict(RepVerdict.incorrect);
    expect(c.state.errors, {'hip_sag'});
    c.toggleError('depth', true);
    c.toggleError('hip_sag', false);
    final label = c.build('  cansou ')!;
    expect(label.errors, ['depth']);
    expect(label.note, 'cansou');
    c.setVerdict(RepVerdict.correct);
    expect(c.build('')!.errors, isEmpty);
    c.close();
  });
}
