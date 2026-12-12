import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../state/motion/motion_cubit.dart';

/// Abre uma tela da análise levando junto o [MotionCubit] (as rotas novas
/// não ficam abaixo do provider da tela anterior).
Future<void> pushMotion(
  BuildContext context,
  Widget page, {
  bool replace = false,
}) {
  final route = MaterialPageRoute<void>(
    builder: (_) =>
        BlocProvider.value(value: context.read<MotionCubit>(), child: page),
  );
  final nav = Navigator.of(context);
  return replace ? nav.pushReplacement(route) : nav.push(route);
}
