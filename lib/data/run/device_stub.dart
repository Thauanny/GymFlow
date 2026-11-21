import '../../domain/running/geo.dart';

/// Fora da web (testes) não há GPS nem som.
bool get geolocationSupported => false;

/// Leituras do GPS. [onError] recebe "denied", "unavailable" ou "timeout".
Stream<GeoFix> watchPosition({void Function(String error)? onError}) =>
    const Stream.empty();

/// O navegador sabe manter a tela acesa?
bool get wakeLockSupported => false;

/// Mantém a tela acesa durante a corrida. Devolve se conseguiu.
Future<bool> keepAwake(bool on) async => false;

/// Bipe curto (troca de trecho). [count] bipes seguidos.
void beep({int count = 1}) {}

/// Vibração (só onde o navegador permite, como no Android).
void vibrate(List<int> pattern) {}

/// Fala um aviso curto (parcial do km). Fora da web, nada.
void speak(String text) {}

/// Há internet? (fora da web, sempre sim)
bool get isOnline => true;
