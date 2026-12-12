import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:gymflow_motion/gymflow_motion.dart';
import 'package:gymflow_motion/mlkit.dart';

import '../../../data/motion/motion_platform_io.dart';
import '../../../data/motion/motion_store.dart';
import '../../../state/motion/motion_cubit.dart';
import 'motion_home_page.dart';
import 'motion_unavailable.dart';

/// A análise roda nesta plataforma? (ML Kit: só Android e iOS)
bool get motionAvailable => Platform.isAndroid || Platform.isIOS;

/// Abre a análise de movimento. Com [profile], já abre as opções dele.
/// O [MotionCubit] vive enquanto a análise está aberta. O detector começa
/// a carregar já aqui (a primeira detecção é lenta) e é liberado na saída.
Future<void> openMotion(
  BuildContext context, {
  MovementProfile? profile,
  String? exerciseId,
}) {
  if (!motionAvailable) return showMotionUnavailable(context);
  final store = context.read<MotionStore>();
  unawaited(LivePoseDetector.warmUp());
  return Navigator.of(context)
      .push(
        MaterialPageRoute<void>(
          builder: (_) => BlocProvider(
            create: (_) => MotionCubit(
              store,
              const FileFrameStore(),
              videos: const FileVideoStore(),
            ),
            child: MotionHomePage(
              initialProfile: profile,
              exerciseId: exerciseId,
            ),
          ),
        ),
      )
      .whenComplete(LivePoseDetector.release);
}
