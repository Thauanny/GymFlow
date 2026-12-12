import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../pose/pose_frame.dart';

/// Guarda os quadros de pose de uma sessão num arquivo JSON, na pasta de
/// documentos do app. Guarda só o nome do arquivo: no iOS o caminho
/// absoluto da pasta muda entre atualizações do app.
abstract final class PoseFrameFiles {
  static Future<Directory> _dir() async {
    final base = await getApplicationDocumentsDirectory();
    final d = Directory('${base.path}/motion');
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  static double _r(double v, int digits) =>
      double.parse(v.toStringAsFixed(digits));

  /// Salva e devolve o nome do arquivo.
  static Future<String> save(String id, List<PoseFrame> frames) async {
    final name = '$id.json';
    final f = File('${(await _dir()).path}/$name');
    final data = [
      for (final fr in frames)
        {
          't': fr.timestamp.inMicroseconds,
          'w': fr.imageWidth,
          'h': fr.imageHeight,
          'l': {
            for (final e in fr.landmarks.entries)
              e.key.name: {
                'x': _r(e.value.x, 1),
                'y': _r(e.value.y, 1),
                'p': _r(e.value.likelihood, 2),
              },
          },
        },
    ];
    await f.writeAsString(jsonEncode(data));
    return name;
  }

  static Future<List<PoseFrame>?> load(String name) async {
    try {
      final f = File('${(await _dir()).path}/$name');
      if (!await f.exists()) return null;
      final list = jsonDecode(await f.readAsString()) as List;
      return [
        for (final j in list) PoseFrame.fromJson(j as Map<String, dynamic>),
      ];
    } catch (_) {
      return null;
    }
  }

  static Future<void> delete(String name) async {
    try {
      await File('${(await _dir()).path}/$name').delete();
    } catch (_) {}
  }
}
