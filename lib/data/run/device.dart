// Recursos do aparelho usados na corrida (GPS, tela acesa, som e vibração).
// Na web usa o navegador; nos testes e fora da web, o stub.
export 'device_stub.dart' if (dart.library.js_interop) 'device_web.dart';
