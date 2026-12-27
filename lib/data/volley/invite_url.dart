// Link de convite do vôlei: na web lê e limpa a URL do navegador; fora dela
// (app e testes) entra o stub, que não tem barra de endereço.
export 'invite_url_stub.dart' if (dart.library.js_interop) 'invite_url_web.dart';
