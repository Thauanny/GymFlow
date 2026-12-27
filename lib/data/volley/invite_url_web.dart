import 'package:web/web.dart' as web;

/// Nome do parâmetro do convite na URL: `...?convite=<código>`.
const inviteParam = 'convite';

/// Código do convite que abriu o app (null quando não veio nenhum).
String? inviteCodeInUrl() {
  final code = Uri.base.queryParameters[inviteParam];
  return code == null || code.isEmpty ? null : code;
}

/// Tira o convite da barra de endereço (sem recarregar a página), para o link
/// não ser aceito de novo ao atualizar ou ao compartilhar o endereço.
void clearInviteFromUrl() {
  try {
    final uri = Uri.base;
    final rest = {
      for (final e in uri.queryParameters.entries)
        if (e.key != inviteParam) e.key: e.value,
    };
    final clean = uri.replace(
      queryParameters: rest.isEmpty ? null : rest,
    );
    web.window.history.replaceState(null, '', clean.toString());
  } catch (_) {
    // navegador sem History API: o convite só fica na barra de endereço
  }
}

/// Monta o link do convite a partir do endereço em que o app está publicado
/// (sem o resto da consulta: o jogador abre o app já no convite).
String inviteLink(String code) {
  final loc = web.window.location;
  return '${loc.origin}${loc.pathname}?$inviteParam=$code';
}
