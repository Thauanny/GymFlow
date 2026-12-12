import 'package:flutter/material.dart';

/// Aviso quando a análise de movimento não roda nesta plataforma.
Future<void> showMotionUnavailable(BuildContext context) => showDialog<void>(
  context: context,
  builder: (ctx) => AlertDialog(
    title: const Text('Análise de movimento'),
    content: const Text(
      'A análise da execução usa a câmera e roda no próprio aparelho. '
      'Ela está disponível no app GymFlow para Android e iPhone.',
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(ctx).pop(),
        child: const Text('Entendi'),
      ),
    ],
  ),
);
