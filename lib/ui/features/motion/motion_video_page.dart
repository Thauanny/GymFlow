import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:gymflow_motion/gymflow_motion.dart';

import '../../../core/theme/app_palette.dart';
import '../../../core/theme/app_text.dart';
import '../../../data/motion/motion_platform_io.dart';
import '../../../state/motion/motion_cubit.dart';
import '../../../state/motion/motion_video_cubit.dart';
import 'motion_result_page.dart';
import 'motion_routes.dart';

/// Processa um vídeo gravado: extrai os quadros, detecta a pose em cada
/// um e abre o resultado. Estado no [MotionVideoCubit].
class MotionVideoPage extends StatelessWidget {
  final MovementProfile profile;
  final String videoPath;
  final String? exerciseId;

  const MotionVideoPage({
    required this.profile,
    required this.videoPath,
    this.exerciseId,
    super.key,
  });

  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (ctx) => MotionVideoCubit(
      reader: MlkitVideoReader(),
      profile: profile,
      library: ctx.read<MotionCubit>(),
      videoPath: videoPath,
      exerciseId: exerciseId,
    )..run(),
    child: BlocConsumer<MotionVideoCubit, MotionVideoState>(
      listenWhen: (a, b) => !a.done && b.done,
      listener: (context, s) => pushMotion(
        context,
        MotionResultPage(
          profile: profile,
          frames: s.frames,
          session: s.session!,
        ),
        replace: true,
      ),
      builder: (context, s) => _body(context, s),
    ),
  );

  Widget _body(BuildContext context, MotionVideoState s) {
    final p = context.pal;
    return Scaffold(
      appBar: AppBar(title: Text(profile.name)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: s.error != null
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.info_outline_rounded, size: 48, color: p.warn),
                    const SizedBox(height: 16),
                    Text(s.error!, textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Voltar'),
                    ),
                  ],
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${(s.progress * 100).round()}%',
                      style: AppText.display(56),
                    ),
                    const SizedBox(height: 16),
                    LinearProgressIndicator(value: s.progress),
                    const SizedBox(height: 16),
                    Text(
                      'Analisando cada quadro do vídeo no aparelho…',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: p.muted),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
