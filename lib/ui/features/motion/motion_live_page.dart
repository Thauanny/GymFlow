import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:gymflow_motion/gymflow_motion.dart';
import 'package:gymflow_motion/widgets.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../../data/motion/motion_platform_io.dart';
import '../../../state/motion/motion_cubit.dart';
import '../../../state/motion/motion_live_cubit.dart';
import '../../../state/motion/motion_ports.dart';
import 'motion_result_page.dart';
import 'motion_routes.dart';

/// Análise ao vivo: câmera + esqueleto + painel, contando as reps e
/// mostrando a avaliação de cada uma assim que termina. Estado no
/// [MotionLiveCubit].
class MotionLivePage extends StatelessWidget {
  final MovementProfile profile;
  final String? exerciseId;
  const MotionLivePage({required this.profile, this.exerciseId, super.key});

  @override
  Widget build(BuildContext context) => _PortraitLock(
    child: BlocProvider(
      create: (ctx) => MotionLiveCubit(
        source: CameraLiveSource(),
        profile: profile,
        library: ctx.read<MotionCubit>(),
        exerciseId: exerciseId,
      )..start(),
      child: const _LiveView(),
    ),
  );
}

class _LiveView extends StatelessWidget {
  const _LiveView();

  void _onChange(BuildContext context, MotionLiveState s) {
    if (s.status == LiveStatus.discarded) {
      Navigator.of(context).pop();
    } else if (s.status == LiveStatus.finished) {
      final cubit = context.read<MotionLiveCubit>();
      pushMotion(
        context,
        MotionResultPage(
          profile: cubit.profile,
          frames: s.frames,
          session: s.session!,
        ),
        replace: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<MotionLiveCubit>();
    final profile = cubit.profile;
    final source = cubit.source as CameraLiveSource;
    return MultiBlocListener(
      listeners: [
        BlocListener<MotionLiveCubit, MotionLiveState>(
          listenWhen: (a, b) => a.status != b.status,
          listener: _onChange,
        ),
        BlocListener<MotionLiveCubit, MotionLiveState>(
          listenWhen: (a, b) => b.repMarks.length > a.repMarks.length,
          listener: (_, _) => HapticFeedback.mediumImpact(),
        ),
        BlocListener<MotionLiveCubit, MotionLiveState>(
          listenWhen: (a, b) => !a.armed && b.armed,
          listener: (_, _) => HapticFeedback.heavyImpact(),
        ),
      ],
      // A tela só se refaz quando o status muda (abrir, trocar câmera,
      // erro). A cada pose, só o esqueleto, a dica e o painel se redesenham.
      child: BlocBuilder<MotionLiveCubit, MotionLiveState>(
        buildWhen: (a, b) =>
            a.status != b.status || a.front != b.front || a.error != b.error,
        builder: (context, s) {
          final c = source.controller;
          final ready =
              c != null &&
              c.value.isInitialized &&
              s.status != LiveStatus.starting &&
              s.status != LiveStatus.failed;
          return Scaffold(
            backgroundColor: Colors.black,
            body: SafeArea(
              child: Stack(
                children: [
                  if (ready)
                    Center(
                      child: AspectRatio(
                        aspectRatio: 1 / c.value.aspectRatio,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            // a frontal vem espelhada do plugin: desfaz, para
                            // a imagem ficar igual à da revisão (sem espelho)
                            Transform.flip(
                              flipX: source.mirrored,
                              child: CameraPreview(c),
                            ),
                            // molde: some quando a pessoa se posiciona
                            BlocBuilder<MotionLiveCubit, MotionLiveState>(
                              buildWhen: (a, b) =>
                                  a.armed != b.armed ||
                                  a.position != b.position,
                              builder: (_, s) => s.armed
                                  ? const SizedBox.shrink()
                                  : PositionGuide(
                                      status: s.position,
                                      fullBody: PositionGate(profile).fullBody,
                                    ),
                            ),
                            RepaintBoundary(
                              child:
                                  BlocSelector<
                                    MotionLiveCubit,
                                    MotionLiveState,
                                    MotionSnapshot?
                                  >(
                                    selector: (s) => s.snapshot,
                                    builder: (_, snap) => SkeletonOverlay(
                                      snapshot: snap,
                                      profile: profile,
                                    ),
                                  ),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    Center(
                      child: s.error == null
                          ? const CircularProgressIndicator()
                          : Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(
                                s.error!,
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: Colors.white),
                              ),
                            ),
                    ),
                  Positioned(
                    top: 8,
                    left: 8,
                    right: 8,
                    child: Row(
                      children: [
                        _RoundButton(
                          icon: Icons.close_rounded,
                          onTap: () => Navigator.of(context).pop(),
                        ),
                        const Spacer(),
                        _RoundButton(
                          icon: Icons.cameraswitch_rounded,
                          onTap: s.busy ? null : cubit.switchCamera,
                        ),
                      ],
                    ),
                  ),
                  if (ready)
                    Positioned(
                      top: 64,
                      left: 16,
                      right: 16,
                      child: BlocBuilder<MotionLiveCubit, MotionLiveState>(
                        buildWhen: (a, b) =>
                            a.lastRep != b.lastRep ||
                            a.tracking != b.tracking ||
                            a.detectorReady != b.detectorReady ||
                            a.armed != b.armed ||
                            a.position != b.position,
                        builder: (_, s) => s.lastRep != null
                            ? RepCard(report: s.lastRep!)
                            : !s.detectorReady
                            ? const _Hint(
                                'Preparando o detector de movimento…',
                                loading: true,
                              )
                            : !s.armed
                            ? PositionChecklist(
                                status: s.position,
                                fallback: profile.setupHint,
                                footnote: CameraLiveSource.records
                                    ? 'O vídeo da série será salvo na sua '
                                          'galeria, no álbum '
                                          '${MotionVideoStore.album}. Você '
                                          'pode apagá-lo quando quiser.'
                                    : null,
                              )
                            : (s.tracking
                                  ? const SizedBox.shrink()
                                  : _Hint(profile.setupHint)),
                      ),
                    ),
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: 12,
                    child: RepaintBoundary(
                      child: BlocBuilder<MotionLiveCubit, MotionLiveState>(
                        buildWhen: (a, b) =>
                            a.snapshot != b.snapshot || a.busy != b.busy,
                        builder: (_, s) => _hud(cubit, s),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _hud(MotionLiveCubit cubit, MotionLiveState s) {
    final profile = cubit.profile;
    return MotionHud(
      snapshot: s.snapshot,
      profile: profile,
      footer: Column(
        children: [
          if (s.curve.length > 2)
            RepCurve(
              points: s.curve,
              repMarks: s.repMarks,
              invert: profile is RepProfile && profile.repConfig.awayIsLower,
            ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: s.busy ? null : cubit.finish,
              icon: s.busy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.stop_rounded),
              label: const Text('Encerrar e ver análise'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Enquanto a câmera está aberta: trava em retrato (as coordenadas da
/// pose assumem quadros em pé) e mantém a tela acesa durante a série.
class _PortraitLock extends StatefulWidget {
  final Widget child;
  const _PortraitLock({required this.child});

  @override
  State<_PortraitLock> createState() => _PortraitLockState();
}

class _PortraitLockState extends State<_PortraitLock> {
  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    WakelockPlus.enable();
  }

  @override
  void dispose() {
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    WakelockPlus.disable();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _RoundButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  const _RoundButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) => IconButton.filled(
    style: IconButton.styleFrom(
      backgroundColor: Colors.black54,
      foregroundColor: Colors.white,
      minimumSize: const Size(44, 44),
    ),
    onPressed: onTap,
    icon: Icon(icon),
  );
}

class _Hint extends StatelessWidget {
  final String text;
  final bool loading;
  const _Hint(this.text, {this.loading = false});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: .65),
      borderRadius: BorderRadius.circular(16),
    ),
    child: Row(
      children: [
        loading
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : const Icon(Icons.crop_free_rounded, color: Colors.white),
        const SizedBox(width: 10),
        Expanded(
          child: Text(text, style: const TextStyle(color: Colors.white)),
        ),
      ],
    ),
  );
}
