// Análise de movimento: só no app Android/iOS (câmera + ML Kit).
// Na web (e nos testes sem plataforma) entra o stub, que só avisa.
export 'motion_entry_stub.dart' if (dart.library.io) 'motion_entry_io.dart';
