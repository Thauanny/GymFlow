import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:gymflow_motion/gymflow_motion.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/theme/app_palette.dart';
import '../../../core/theme/app_text.dart';
import '../../../data/motion/motion_store.dart';
import '../../../state/motion/motion_cubit.dart';
import '../../widgets/app_card.dart';
import 'motion_calibration_page.dart';
import 'motion_live_page.dart';
import 'motion_result_page.dart';
import 'motion_routes.dart';
import 'motion_video_page.dart';

/// Início da análise de movimento: escolher o exercício e o modo
/// (ao vivo ou vídeo), altura do aluno e histórico. Estado no
/// [MotionCubit].
class MotionHomePage extends StatefulWidget {
  final MovementProfile? initialProfile;
  final String? exerciseId;
  const MotionHomePage({this.initialProfile, this.exerciseId, super.key});

  @override
  State<MotionHomePage> createState() => _MotionHomePageState();
}

class _MotionHomePageState extends State<MotionHomePage> {
  MotionCubit get _motion => context.read<MotionCubit>();

  @override
  void initState() {
    super.initState();
    final p = widget.initialProfile;
    if (p != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _chooseMode(p));
    }
  }

  Future<void> _chooseMode(MovementProfile p) async {
    final mode = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(p.name.toUpperCase(), style: AppText.display(28)),
              const SizedBox(height: 6),
              Text(p.setupHint, style: TextStyle(color: ctx.pal.muted)),
              const SizedBox(height: 12),
              ListTile(
                leading: const Icon(Icons.videocam_rounded),
                title: const Text('Ao vivo com a câmera'),
                subtitle: const Text('Contagem e dicas na hora'),
                onTap: () => Navigator.pop(ctx, 'live'),
              ),
              ListTile(
                leading: const Icon(Icons.video_library_rounded),
                title: const Text('Analisar vídeo da galeria'),
                subtitle: const Text('Mais preciso; leva alguns segundos'),
                onTap: () => Navigator.pop(ctx, 'gallery'),
              ),
              ListTile(
                leading: const Icon(Icons.fiber_manual_record_rounded),
                title: const Text('Gravar um vídeo agora'),
                onTap: () => Navigator.pop(ctx, 'record'),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || mode == null) return;
    final tuned = _motion.tuned(p);
    if (mode == 'live') {
      await pushMotion(
        context,
        MotionLivePage(profile: tuned, exerciseId: widget.exerciseId),
      );
    } else {
      final file = await ImagePicker().pickVideo(
        source: mode == 'record' ? ImageSource.camera : ImageSource.gallery,
        maxDuration: const Duration(minutes: 2),
      );
      if (!mounted || file == null) return;
      await pushMotion(
        context,
        MotionVideoPage(
          profile: tuned,
          videoPath: file.path,
          exerciseId: widget.exerciseId,
        ),
      );
    }
  }

  Future<void> _editHeight() async {
    final ctrl = TextEditingController(
      text: _motion.state.heightCm.round().toString(),
    );
    final v = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Altura (cm)'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          autofocus: true,
          decoration: const InputDecoration(
            helperText: 'Usada para medir distâncias e velocidade em cm e m/s.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, double.tryParse(ctrl.text)),
            child: const Text('Salvar'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (v != null) await _motion.setHeight(v);
  }

  Future<void> _openSession(MotionSession s) async {
    final p = s.profile;
    if (p == null) return;
    final frames = await _motion.framesOf(s);
    if (!mounted) return;
    if (frames == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Os quadros desta análise não estão neste aparelho.'),
        ),
      );
      return;
    }
    await pushMotion(
      context,
      MotionResultPage(profile: _motion.tuned(p), frames: frames, session: s),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Análise de movimento'),
        actions: [
          IconButton(
            tooltip: 'Calibração (personal)',
            icon: const Icon(Icons.tune_rounded),
            onPressed: () => pushMotion(context, const MotionCalibrationPage()),
          ),
        ],
      ),
      body: BlocBuilder<MotionCubit, MotionState>(
        builder: (context, state) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            AppCard(
              onTap: _editHeight,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              child: Row(
                children: [
                  const Icon(Icons.height_rounded),
                  const SizedBox(width: 12),
                  Expanded(child: Text('Altura: ${state.heightCm.round()} cm')),
                  Text('Alterar', style: TextStyle(color: p.muted)),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Text('ESCOLHA O MOVIMENTO', style: AppText.eyebrow(p.muted)),
            const SizedBox(height: 8),
            for (final prof in allProfiles)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: AppCard(
                  onTap: () => _chooseMode(prof),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 14,
                  ),
                  child: Row(
                    children: [
                      Icon(_iconOf(prof), color: p.accent),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              prof.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                              ),
                            ),
                            Text(
                              _kindOf(prof),
                              style: TextStyle(color: p.muted, fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right_rounded),
                    ],
                  ),
                ),
              ),
            if (state.sessions.isNotEmpty) ...[
              const SizedBox(height: 18),
              Text('ANÁLISES RECENTES', style: AppText.eyebrow(p.muted)),
              const SizedBox(height: 8),
              for (final s in state.sessions)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: AppCard(
                    onTap: () => _openSession(s),
                    onLongPress: () => _confirmDelete(s),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Text(
                          '${s.score}',
                          style: AppText.display(
                            30,
                            color: s.score >= 80 ? p.highlight : p.warn,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                s.profile?.name ?? s.profileId,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                '${_date(s.date)} · '
                                '${s.source == MotionSource.live ? 'ao vivo' : 'vídeo'}'
                                '${s.reps > 0 ? ' · ${s.reps} reps' : ''}'
                                '${s.labels.isNotEmpty ? ' · marcada' : ''}',
                                style: TextStyle(color: p.muted, fontSize: 13),
                              ),
                              if (s.cues.isNotEmpty)
                                Text(
                                  s.cues.first,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: p.warn, fontSize: 13),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDelete(MotionSession s) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Apagar esta análise?'),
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
    if (ok == true) await _motion.delete(s);
  }

  static String _date(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')} '
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  static String _kindOf(MovementProfile p) => switch (p) {
    RepProfile() => 'Repetições · câmera de lado',
    HoldProfile() => 'Isométrico · câmera de lado',
    GaitProfile() => 'Passada · câmera de lado',
  };

  static IconData _iconOf(MovementProfile p) => switch (p.pattern) {
    MovementPattern.gait => Icons.directions_walk_rounded,
    MovementPattern.isometricHold => Icons.timer_rounded,
    MovementPattern.squat ||
    MovementPattern.lunge ||
    MovementPattern.hipHinge ||
    MovementPattern.hipExtension => Icons.accessibility_new_rounded,
    _ => Icons.fitness_center_rounded,
  };
}
