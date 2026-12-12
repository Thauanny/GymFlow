import 'package:flutter/widgets.dart';
import 'package:gymflow_motion/gymflow_motion.dart';

import 'motion_unavailable.dart';

/// A análise roda nesta plataforma?
bool get motionAvailable => false;

/// Abre a análise de movimento (na web, só avisa).
Future<void> openMotion(
  BuildContext context, {
  MovementProfile? profile,
  String? exerciseId,
}) => showMotionUnavailable(context);
