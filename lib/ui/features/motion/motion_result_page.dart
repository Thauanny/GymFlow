import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:gymflow_motion/gymflow_motion.dart';
import 'package:gymflow_motion/mlkit.dart' show FrameClip, FrameClipView;
import 'package:gymflow_motion/widgets.dart';
import 'package:video_player/video_player.dart';

import '../../../ai/gemini/gemini_settings.dart';
import '../../../ai/motion_coach.dart';
import '../../../core/theme/app_palette.dart';
import '../../../core/theme/app_text.dart';
import '../../../data/motion/motion_store.dart';
import '../../../state/motion/motion_cubit.dart';
import '../../../state/motion/motion_ports.dart';
import '../../../state/motion/motion_result_cubit.dart';
import '../../widgets/app_card.dart';
import 'motion_label_sheet.dart';

/// Resultado de uma análise: reprodução com o esqueleto, curva, avaliação
/// de cada rep, análise do personal IA e marcação pelo personal. Estado
/// no [MotionResultCubit].
class MotionResultPage extends StatelessWidget {
  final MovementProfile profile;
  final List<PoseFrame> frames;
  final MotionSession session;

  const MotionResultPage({
    required this.profile,
    required this.frames,
    required this.session,
    super.key,
  });

  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (ctx) => MotionResultCubit(
      profile: profile,
      frames: frames,
      session: session,
      library: ctx.read<MotionCubit>(),
      coach: () {
        final client = ctx.read<GeminiSettingsCubit>().client();
        return client == null ? null : MotionCoach(client).reviewRaw;
      },
    ),
    child: const _ResultView(),
  );
}

/// Guarda só os players (vídeo e replay do esqueleto), que precisam do
/// ciclo de vida do widget; a posição vai para o cubit.
class _ResultView extends StatefulWidget {
  const _ResultView();

  @override
  State<_ResultView> createState() => _ResultViewState();
}

class _ResultViewState extends State<_ResultView>
    with SingleTickerProviderStateMixin {
  late final MotionResultCubit _cubit = context.read<MotionResultCubit>();
  late final Duration _length = _cubit.length;

  VideoPlayerController? _video;

  /// Replay leve (miniaturas), quando a série não gravou vídeo.
  FrameClip? _clip;
  late final AnimationController _replay =
      AnimationController(
          vsync: this,
          duration: _length == Duration.zero
              ? const Duration(seconds: 1)
              : _length,
        )
        ..addListener(_onReplay)
        ..addStatusListener((_) => _onReplay());

  @override
  void initState() {
    super.initState();
    _initVideo();
  }

  Future<void> _initVideo() async {
    final path = _cubit.state.session.videoPath;
    if (path == null || !File(path).existsSync()) return;
    if (FrameClip.isClip(path)) {
      final clip = await FrameClip.load(path);
      if (clip == null || !mounted) return;
      _clip = clip;
      _cubit.videoReady();
      return;
    }
    final c = VideoPlayerController.file(File(path));
    try {
      await c.initialize();
    } catch (_) {
      await c.dispose();
      return;
    }
    if (!mounted) {
      await c.dispose();
      return;
    }
    _video = c;
    c.addListener(
      () => _cubit.tick(c.value.position, playing: c.value.isPlaying),
    );
    _cubit.videoReady();
  }

  void _onReplay() =>
      _cubit.tick(_length * _replay.value, playing: _replay.isAnimating);

  void _togglePlay() {
    final v = _video;
    if (v != null) {
      v.value.isPlaying ? v.pause() : v.play();
    } else if (_replay.isAnimating) {
      _replay.stop();
    } else {
      if (_replay.value >= 1) _replay.value = 0;
      _replay.forward();
    }
  }

  void _seek(Duration d) {
    final v = _video;
    if (v != null) {
      v.seekTo(d);
    } else if (_length > Duration.zero) {
      _replay.value = d.inMicroseconds / _length.inMicroseconds;
    }
    _cubit.tick(d);
  }

  Future<void> _label(RepReport r) async {
    final label = await showRepLabelSheet(
      context,
      profile: _cubit.profile,
      rep: r,
      current: _cubit.state.session.labels[r.index],
    );
    if (label != null) await _cubit.label(r.index, label);
  }

  Future<void> _deleteVideo() async {
    final inGallery = _cubit.state.session.inGallery;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Apagar o vídeo?'),
        content: Text(
          'A análise continua salva e dá para rever pelo esqueleto.'
          '${inGallery ? '\n\nA cópia na galeria (álbum '
                    '${MotionVideoStore.album}) não é apagada por aqui: '
                    'apague pela galeria se quiser.' : ''}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Apagar'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final v = _video;
    _video = null;
    _clip = null;
    await v?.pause();
    await _cubit.deleteVideo();
    await v?.dispose();
  }

  @override
  void dispose() {
    _video?.dispose();
    _replay.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<MotionResultCubit, MotionResultState>(
        builder: (context, state) => _build(context, state),
      );

  Widget _build(BuildContext context, MotionResultState state) {
    final p = context.pal;
    final prof = _cubit.profile;
    final report = _cubit.report;
    final frames = _cubit.frames;
    final session = state.session;
    final snap = _cubit.snapshot;
    final repNow = _cubit.repNow;
    final video = state.hasVideo ? _video : null;
    final clip = state.hasVideo ? _clip : null;
    final aspect =
        video?.value.aspectRatio ??
        clip?.aspect ??
        frameAspect(frames.isEmpty ? null : frames.first);

    return Scaffold(
      appBar: AppBar(title: Text(prof.name)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * .6,
              ),
              child: AspectRatio(
                aspectRatio: aspect,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (video != null)
                      VideoPlayer(video)
                    else if (clip != null)
                      FrameClipView(clip: clip, position: state.position)
                    else
                      const ColoredBox(color: Color(0xFF1B1B1E)),
                    SkeletonOverlay(
                      snapshot: snap,
                      profile: prof,
                      highlightBad: repNow?.failed.isNotEmpty,
                    ),
                  ],
                ),
              ),
            ),
          ),
          Row(
            children: [
              IconButton(
                onPressed: _togglePlay,
                icon: Icon(
                  state.playing
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded,
                ),
              ),
              Expanded(
                child: Slider(
                  value: _cubit.progress,
                  onChanged: (v) => _seek(_length * v),
                ),
              ),
            ],
          ),
          if (video == null && clip == null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'Vídeo indisponível: mostrando só o esqueleto.',
                style: TextStyle(color: p.muted, fontSize: 12),
              ),
            )
          else if (session.source == MotionSource.live)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Icon(Icons.photo_library_outlined, size: 18, color: p.muted),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      clip != null
                          ? 'Replay leve (imagens da câmera), guardado só '
                                'no app.'
                          : session.inGallery
                          ? 'Cópia salva na galeria, álbum '
                                '${MotionVideoStore.album}.'
                          : 'Vídeo guardado só no app.',
                      style: TextStyle(color: p.muted, fontSize: 12),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _deleteVideo,
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    label: const Text('Apagar vídeo'),
                  ),
                ],
              ),
            ),
          if (prof is RepProfile && report.timeline.isNotEmpty)
            AppCard(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              child: RepCurve(
                points: [
                  for (final s in report.timeline)
                    if (s.tracking)
                      (
                        s.t.inMilliseconds / 1000,
                        s.metrics[prof.repSignal] ?? double.nan,
                      ),
                ],
                repMarks: [
                  for (final r in report.reps)
                    r.rep.turnAt.inMilliseconds / 1000,
                ],
                invert: prof.repConfig.awayIsLower,
                cursor: state.position.inMilliseconds / 1000,
                onSeek: (t) =>
                    _seek(Duration(milliseconds: (t * 1000).round())),
                onRep: (i) => _seek(report.reps[i].rep.start),
                line: p.accent,
                fill: p.accent.withValues(alpha: .15),
                text: p.text,
              ),
            ),
          const SizedBox(height: 12),
          _Summary(report: report),
          const SizedBox(height: 12),
          _CoachCard(
            feedback: state.coach,
            loading: state.coachLoading,
            error: state.coachError,
            onAsk: _cubit.askCoach,
          ),
          if (report.reps.isNotEmpty) ...[
            const SizedBox(height: 18),
            Text('REPETIÇÕES', style: AppText.eyebrow(p.muted)),
            const SizedBox(height: 8),
            for (final r in report.reps) ...[
              RepCard(
                report: r,
                totalReps: report.reps.length,
                background: p.card,
                text: p.text,
                muted: p.muted,
                good: p.highlight,
                bad: p.danger,
                onTap: () => _seek(r.rep.start),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () => _label(r),
                  icon: Icon(
                    session.labels[r.index] == null
                        ? Icons.rate_review_outlined
                        : (session.labels[r.index]!.verdict ==
                                  RepVerdict.correct
                              ? Icons.check_circle_rounded
                              : Icons.cancel_rounded),
                  ),
                  label: Text(
                    session.labels[r.index] == null
                        ? 'Marcar (personal)'
                        : 'Marcada pelo personal',
                  ),
                ),
              ),
              const SizedBox(height: 4),
            ],
          ],
        ],
      ),
    );
  }
}

/// Nota, números e checagens da sessão (isométrico/marcha).
class _Summary extends StatelessWidget {
  final SessionReport report;
  const _Summary({required this.report});

  static const _statLabels = {
    'reps': 'Repetições',
    'tempo_s': 'Tempo na posição (s)',
    'tempo_bom_s': 'Com boa técnica (s)',
    'pct_bom': 'Boa técnica (%)',
    'passos': 'Passos',
    'cadencia_ppm': 'Cadência (passos/min)',
    'flexao_joelho_balanco_esq': 'Joelho no balanço — esq. (°)',
    'flexao_joelho_balanco_dir': 'Joelho no balanço — dir. (°)',
    'inclinacao_tronco': 'Inclinação do tronco (°)',
    'assimetria_pct': 'Assimetria (%)',
    'canela_no_contato': 'Canela no contato (°)',
    'oscilacao_vertical_cm': 'Oscilação vertical (cm)',
  };

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final r = report;
    final good = r.score >= 80;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '${r.score}',
                style: AppText.display(48, color: good ? p.highlight : p.warn),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  good ? 'Boa execução' : 'Pontos a ajustar',
                  style: AppText.display(26),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final e in r.stats.entries)
            if (!e.value.isNaN && _statLabels[e.key] != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _statLabels[e.key]!,
                        style: TextStyle(color: p.muted),
                      ),
                    ),
                    Text(
                      e.value.toStringAsFixed(e.value.abs() >= 10 ? 0 : 1),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
          for (final c in r.results.where((c) => !c.skipped))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    c.passed ? Icons.check_circle_rounded : Icons.error_rounded,
                    size: 18,
                    color: c.passed ? p.highlight : p.danger,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(c.summary),
                        if (c.cue != null)
                          Text(c.cue!, style: TextStyle(color: p.danger)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          if (r.reps.isNotEmpty && r.topCues.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('PRINCIPAL AJUSTE', style: AppText.eyebrow(p.muted)),
            const SizedBox(height: 4),
            Text(r.topCues.first, style: TextStyle(color: p.danger)),
          ],
        ],
      ),
    );
  }
}

/// Análise em linguagem natural do Gemini (a partir dos números).
class _CoachCard extends StatelessWidget {
  final CoachFeedback? feedback;
  final bool loading;
  final String? error;
  final VoidCallback onAsk;

  const _CoachCard({
    required this.feedback,
    required this.loading,
    required this.error,
    required this.onAsk,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final f = feedback;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.auto_awesome_rounded, color: p.accent),
              const SizedBox(width: 8),
              Text('PERSONAL IA', style: AppText.eyebrow(p.muted)),
            ],
          ),
          const SizedBox(height: 8),
          if (f == null) ...[
            Text(
              'A análise acima é feita no aparelho. Se quiser uma segunda '
              'opinião, o Gemini confere os números desta série e diz o que '
              'corrigir primeiro. Nenhuma imagem sai do aparelho.',
              style: TextStyle(color: p.muted),
            ),
            if (error != null) ...[
              const SizedBox(height: 8),
              Text(error!, style: TextStyle(color: p.danger)),
            ],
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: loading ? null : onAsk,
              icon: loading
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.psychology_rounded),
              label: const Text('Conferir com o personal IA'),
            ),
          ] else ...[
            Text(
              switch (f.verdict) {
                CoachVerdict.correct => 'Execução correta',
                CoachVerdict.adjust => 'Ajustar',
                CoachVerdict.incorrect => 'Execução incorreta',
              },
              style: AppText.display(
                24,
                color: f.verdict == CoachVerdict.correct
                    ? p.highlight
                    : (f.verdict == CoachVerdict.adjust ? p.warn : p.danger),
              ),
            ),
            const SizedBox(height: 6),
            Text(f.summary),
            for (final (i, pr) in f.priorities.indexed) ...[
              const SizedBox(height: 8),
              Text(
                '${i + 1}. ${pr.issue}'
                '${pr.reps.isEmpty ? '' : ' (reps ${pr.reps.join(', ')})'}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              Text(pr.cue),
            ],
            if (f.positives.isNotEmpty) ...[
              const SizedBox(height: 8),
              for (final s in f.positives)
                Text('✓ $s', style: TextStyle(color: p.highlight)),
            ],
            if (f.nextSet != null) ...[
              const SizedBox(height: 8),
              Text(
                'Próxima série: ${f.nextSet}',
                style: TextStyle(color: p.muted),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
