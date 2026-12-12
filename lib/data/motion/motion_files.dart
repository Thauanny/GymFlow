// Arquivos da análise de movimento (quadros e vídeos): só existem no app
// Android/iOS. Na web (e nos testes sem plataforma) não há o que apagar.
export 'motion_files_stub.dart' if (dart.library.io) 'motion_files_io.dart';
