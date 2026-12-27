/// Nome do parâmetro do convite na URL: `...?convite=<código>`.
const inviteParam = 'convite';

/// Código do convite que abriu o app (null quando não veio nenhum).
/// Fora da web a URL não existe; os testes injetam o código à mão.
String? inviteCodeInUrl() => Uri.base.queryParameters[inviteParam];

/// Tira o convite da barra de endereço (sem recarregar a página), para o link
/// não ser aceito de novo ao atualizar. Fora da web não há o que limpar.
void clearInviteFromUrl() {}

/// Monta o link do convite a partir do endereço atual do app.
String inviteLink(String code) {
  final base = Uri.base;
  return base
      .replace(
        queryParameters: {
          for (final e in base.queryParameters.entries)
            if (e.key != inviteParam) e.key: e.value,
          inviteParam: code,
        },
      )
      .toString();
}
