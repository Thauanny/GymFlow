import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Apaga os quadros (`motion/`) e os vídeos (`motion_videos/`) que a
/// análise guardou no app. As cópias na galeria (álbum GymFlow) ficam:
/// o app não pode apagá-las; o usuário apaga pela galeria.
Future<void> clearMotionFiles() async {
  if (!Platform.isAndroid && !Platform.isIOS) return;
  try {
    final docs = await getApplicationDocumentsDirectory();
    for (final name in const ['motion', 'motion_videos']) {
      final dir = Directory('${docs.path}/$name');
      if (await dir.exists()) await dir.delete(recursive: true);
    }
  } catch (_) {
    // sem pasta de documentos (ou já apagada): nada a fazer
  }
}
