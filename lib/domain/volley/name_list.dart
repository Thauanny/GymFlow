/// Lê uma lista de nomes colada do WhatsApp.
///
/// A lista costuma vir numerada e com enfeites: `1. João`, `2 - Maria`,
/// `3) Pedro 🏐`, `*4.* Ana (confirmada)`. Aqui sai só o nome.
List<String> parseNameList(String text) {
  final names = <String>[];
  final seen = <String>{};
  for (final raw in text.split(RegExp(r'[\n;,]'))) {
    final name = _clean(raw);
    if (name.isEmpty) continue;
    final key = name.toLowerCase();
    if (!seen.add(key)) continue; // nome repetido na mesma lista colada
    names.add(name);
  }
  return names;
}

/// Cabeçalhos comuns da lista do grupo, que não são nomes.
final _headers = RegExp(
  r'^(lista|vôlei|volei|v[óo]lei|pelada|quadra|areia|confirmados?|'
  r'reservas?|time\s*[a-z0-9]?|hor[áa]rio|local|data|p?ix|valor)\b',
  caseSensitive: false,
);

String _clean(String raw) {
  var s = raw.trim();
  if (s.isEmpty) return '';
  // marcações do WhatsApp (*negrito*, _itálico_, ~riscado~)
  s = s.replaceAll(RegExp(r'[*_~`]'), '').trim();
  // numeração no começo: "1.", "01 -", "2)", "3:" , "-", "•"
  s = s.replaceFirst(RegExp(r'^\s*(\d{1,3}\s*[.)\-:]?\s*|[-•·–>]\s*)'), '');
  // observações entre parênteses ou depois de "-" (ex.: "João (leva bola)")
  s = s.replaceAll(RegExp(r'\([^)]*\)'), '');
  // emojis e símbolos fora do alfabeto (apóstrofo fica: D'Ávila)
  s = s.replaceAll(RegExp(r"[^\p{L}\p{M}\s.'-]", unicode: true), ' ');
  s = s.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (s.length < 2) return '';
  if (_headers.hasMatch(s)) return '';
  // nada de linhas que viraram só pontuação
  if (!RegExp(r'\p{L}', unicode: true).hasMatch(s)) return '';
  return s
      .split(' ')
      .map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}')
      .join(' ');
}
