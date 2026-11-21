import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

import '../../domain/running/geo.dart';

bool get geolocationSupported => true;

/// Leituras do GPS pelo navegador. A permissão é pedida ao ouvir o stream.
Stream<GeoFix> watchPosition({void Function(String error)? onError}) {
  late StreamController<GeoFix> controller;
  int? watchId;
  controller = StreamController<GeoFix>(
    onListen: () {
      final success = ((web.GeolocationPosition p) {
        controller.add(
          GeoFix(
            p.coords.latitude,
            p.coords.longitude,
            p.coords.accuracy,
            p.timestamp.toInt(),
          ),
        );
      }).toJS;
      final failure = ((web.GeolocationPositionError e) {
        onError?.call(switch (e.code) {
          1 => 'denied',
          3 => 'timeout',
          _ => 'unavailable',
        });
      }).toJS;
      watchId = web.window.navigator.geolocation.watchPosition(
        success,
        failure,
        web.PositionOptions(
          enableHighAccuracy: true,
          maximumAge: 1000,
          timeout: 20000,
        ),
      );
    },
    onCancel: () {
      final id = watchId;
      if (id != null) web.window.navigator.geolocation.clearWatch(id);
    },
  );
  return controller.stream;
}

web.WakeLockSentinel? _lock;
bool _wantAwake = false, _listening = false;

bool get wakeLockSupported =>
    (web.window.navigator as JSObject).has('wakeLock');

Future<bool> _acquire() async {
  try {
    _lock = await web.window.navigator.wakeLock.request('screen').toDart;
    return true;
  } catch (_) {
    return false;
  }
}

/// Mantém a tela acesa (a corrida pede a tela ligada para o GPS continuar).
///
/// O navegador solta a trava sempre que a página sai de vista (trocar de app,
/// bloquear no botão). Por isso a trava é pedida de novo quando a página volta.
Future<bool> keepAwake(bool on) async {
  _wantAwake = on;
  if (!on) {
    try {
      await _lock?.release().toDart;
    } catch (_) {}
    _lock = null;
    return false;
  }
  if (!_listening) {
    _listening = true;
    web.document.addEventListener(
      'visibilitychange',
      ((web.Event _) {
        if (_wantAwake && web.document.visibilityState == 'visible') {
          _acquire();
        }
      }).toJS,
    );
  }
  return _acquire();
}

web.AudioContext? _audio;

/// Bipes curtos pelo Web Audio (precisa de um toque anterior da pessoa).
void beep({int count = 1}) {
  try {
    final ctx = _audio ??= web.AudioContext();
    for (var i = 0; i < count; i++) {
      final start = ctx.currentTime + i * .28;
      final osc = ctx.createOscillator();
      final gain = ctx.createGain();
      osc.frequency.value = 880;
      gain.gain.value = .25;
      osc.connect(gain);
      gain.connect(ctx.destination);
      osc.start(start);
      osc.stop(start + .16);
    }
  } catch (_) {}
}

void vibrate(List<int> pattern) {
  try {
    web.window.navigator.vibrate([for (final n in pattern) n.toJS].toJS);
  } catch (_) {}
}

/// Fala um aviso curto em português (parcial do km), por cima da música.
void speak(String text) {
  try {
    final u = web.SpeechSynthesisUtterance(text)
      ..lang = 'pt-BR'
      ..rate = 1.05;
    web.window.speechSynthesis.speak(u);
  } catch (_) {}
}

/// Há internet agora (o mapa baixa as ruas; o GPS funciona sem).
bool get isOnline {
  try {
    return web.window.navigator.onLine;
  } catch (_) {
    return true;
  }
}
