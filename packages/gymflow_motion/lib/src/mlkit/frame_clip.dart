import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:camera/camera.dart';
import 'package:flutter/widgets.dart';

/// Replay leve da série: miniaturas coloridas da câmera, alguns quadros
/// por segundo, quando não dá para gravar vídeo (ex.: emuladores, onde
/// gravar e analisar ao mesmo tempo gira a imagem e trava a detecção).
///
/// Formato `.gfclip`: 'GFC2', 1 byte (1 = câmera frontal; a imagem é
/// guardada sem espelho, igual à prévia ao vivo) e, por quadro, ms (u32), largura e altura
/// (u16), tamanho (u32) e os pixels RGB comprimidos (zlib).
class FrameClipWriter {
  static const ext = 'gfclip';

  final String path;
  final Duration every;
  final int longSide;
  final IOSink _sink;
  Duration? _last;
  int _count = 0;

  FrameClipWriter._(this.path, this.every, this.longSide, bool mirrored)
    : _sink = File(path).openWrite() {
    _sink.add([...'GFC2'.codeUnits, mirrored ? 1 : 0]);
  }

  /// Abre um arquivo novo na pasta temporária.
  static Future<FrameClipWriter> create({
    Duration every = const Duration(milliseconds: 100),
    int longSide = 200,
    bool mirrored = false,
  }) async {
    final dir = await Directory.systemTemp.createTemp('gfclip');
    return FrameClipWriter._(
      '${dir.path}/serie.$ext',
      every,
      longSide,
      mirrored,
    );
  }

  static final _zlib = ZLibCodec(level: 1);

  /// Guarda uma miniatura do quadro (no máximo uma a cada [every]).
  /// [rotation] é a do ML Kit: girar a imagem nesse ângulo (horário) a põe
  /// em pé, no mesmo espaço dos pontos da pose.
  void add(CameraImage img, Duration t, int rotation) {
    final last = _last;
    if (last != null && t - last < every) return;
    final rgb = _thumb(img, rotation, longSide);
    if (rgb == null) return;
    _last = t;
    _count++;
    final data = _zlib.encode(rgb.$3);
    final head = ByteData(12)
      ..setUint32(0, t.inMilliseconds)
      ..setUint16(4, rgb.$1)
      ..setUint16(6, rgb.$2)
      ..setUint32(8, data.length);
    _sink
      ..add(head.buffer.asUint8List())
      ..add(data);
  }

  /// Fecha o arquivo e devolve o caminho (null se não guardou nada).
  Future<String?> close() async {
    await _sink.close();
    if (_count > 0) return path;
    await discard();
    return null;
  }

  Future<void> discard() async {
    try {
      await _sink.close();
    } catch (_) {}
    try {
      await File(path).parent.delete(recursive: true);
    } catch (_) {}
  }

  /// Miniatura RGB em pé (largura, altura, pixels) a partir de NV21
  /// (Android) ou BGRA (iOS, que já chega em pé).
  static (int, int, Uint8List)? _thumb(
    CameraImage img,
    int rotation,
    int longSide,
  ) {
    if (img.planes.length != 1) return null;
    final plane = img.planes.first;
    final src = plane.bytes, stride = plane.bytesPerRow;
    final w = img.width, h = img.height;
    final bgra = img.format.group == ImageFormatGroup.bgra8888;
    if (!bgra && img.format.group != ImageFormatGroup.nv21) return null;
    final rot = bgra ? 0 : rotation % 360;
    final uw = rot % 180 == 0 ? w : h, uh = rot % 180 == 0 ? h : w;
    final scale = longSide / (uw > uh ? uw : uh);
    final ow = (uw * scale).round(), oh = (uh * scale).round();
    if (ow <= 0 || oh <= 0) return null;
    final out = Uint8List(ow * oh * 3);
    final uvBase = stride * h;
    var o = 0;
    for (var oy = 0; oy < oh; oy++) {
      final uy = (oy / scale).floor().clamp(0, uh - 1);
      for (var ox = 0; ox < ow; ox++) {
        final ux = (ox / scale).floor().clamp(0, uw - 1);
        // ponto em pé (ux, uy) → ponto na imagem do sensor (sx, sy)
        final int sx, sy;
        switch (rot) {
          case 90:
            sx = uy;
            sy = h - 1 - ux;
          case 180:
            sx = w - 1 - ux;
            sy = h - 1 - uy;
          case 270:
            sx = w - 1 - uy;
            sy = ux;
          default:
            sx = ux;
            sy = uy;
        }
        int r, g, b;
        if (bgra) {
          final i = sy * stride + sx * 4;
          if (i + 2 >= src.length) return null;
          b = src[i];
          g = src[i + 1];
          r = src[i + 2];
        } else {
          final yi = sy * stride + sx;
          final ci = uvBase + (sy >> 1) * stride + (sx & ~1);
          if (ci + 1 >= src.length) return null;
          final y = src[yi] - 16, v = src[ci] - 128, u = src[ci + 1] - 128;
          final c = 298 * (y < 0 ? 0 : y);
          r = (c + 409 * v + 128) >> 8;
          g = (c - 100 * u - 208 * v + 128) >> 8;
          b = (c + 516 * u + 128) >> 8;
        }
        out[o++] = r.clamp(0, 255);
        out[o++] = g.clamp(0, 255);
        out[o++] = b.clamp(0, 255);
      }
    }
    return (ow, oh, out);
  }
}

/// Replay leve aberto para a revisão.
class FrameClip {
  final List<Duration> times;
  final List<(int, int, Uint8List)> _frames; // comprimidos

  /// Veio da câmera frontal (a imagem fica sem espelho, como a prévia).
  final bool mirrored;

  FrameClip._(this.times, this._frames, this.mirrored);

  static bool isClip(String path) => path.endsWith('.${FrameClipWriter.ext}');

  /// Proporção (largura/altura) das miniaturas.
  double get aspect => _frames.isEmpty || _frames.first.$2 == 0
      ? 9 / 16
      : _frames.first.$1 / _frames.first.$2;

  static Future<FrameClip?> load(String path) async {
    try {
      final bytes = await File(path).readAsBytes();
      if (bytes.length < 4) return null;
      final magic = String.fromCharCodes(bytes, 0, 4);
      if (magic != 'GFC1' && magic != 'GFC2') return null;
      final mirrored = magic == 'GFC2' && bytes.length > 4 && bytes[4] == 1;
      final view = ByteData.sublistView(bytes);
      final times = <Duration>[];
      final frames = <(int, int, Uint8List)>[];
      var i = magic == 'GFC2' ? 5 : 4;
      while (i + 12 <= bytes.length) {
        final ms = view.getUint32(i);
        final w = view.getUint16(i + 4), h = view.getUint16(i + 6);
        final n = view.getUint32(i + 8);
        i += 12;
        if (i + n > bytes.length) break; // fim cortado
        times.add(Duration(milliseconds: ms));
        frames.add((w, h, Uint8List.sublistView(bytes, i, i + n)));
        i += n;
      }
      return frames.isEmpty ? null : FrameClip._(times, frames, mirrored);
    } catch (e) {
      debugPrint('clip: $e');
      return null;
    }
  }

  /// Último quadro até [t].
  int indexAt(Duration t) {
    var lo = 0, hi = times.length - 1;
    while (lo < hi) {
      final mid = (lo + hi + 1) >> 1;
      if (times[mid] <= t) {
        lo = mid;
      } else {
        hi = mid - 1;
      }
    }
    return lo;
  }

  Future<ui.Image> image(int index) {
    final (w, h, data) = _frames[index];
    final rgb = ZLibCodec().decode(data);
    final rgba = Uint8List(w * h * 4);
    for (var p = 0, q = 0; p + 2 < rgb.length; p += 3, q += 4) {
      rgba[q] = rgb[p];
      rgba[q + 1] = rgb[p + 1];
      rgba[q + 2] = rgb[p + 2];
      rgba[q + 3] = 255;
    }
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      rgba,
      w,
      h,
      ui.PixelFormat.rgba8888,
      done.complete,
    );
    return done.future;
  }
}

/// Mostra o quadro do replay leve no instante [position].
class FrameClipView extends StatefulWidget {
  final FrameClip clip;
  final Duration position;
  const FrameClipView({required this.clip, required this.position, super.key});

  @override
  State<FrameClipView> createState() => _FrameClipViewState();
}

class _FrameClipViewState extends State<FrameClipView> {
  ui.Image? _image;
  int _shown = -1, _wanted = -1;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(FrameClipView old) {
    super.didUpdateWidget(old);
    _sync();
  }

  Future<void> _sync() async {
    _wanted = widget.clip.indexAt(widget.position);
    if (_loading || _wanted == _shown) return;
    _loading = true;
    while (_wanted != _shown && mounted) {
      final i = _wanted;
      final img = await widget.clip.image(i);
      if (!mounted) {
        img.dispose();
        break;
      }
      setState(() {
        _image?.dispose();
        _image = img;
        _shown = i;
      });
    }
    _loading = false;
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _image == null
      ? const ColoredBox(color: Color(0xFF1B1B1E))
      : RawImage(
          image: _image,
          fit: BoxFit.fill,
          filterQuality: FilterQuality.medium,
        );
}
