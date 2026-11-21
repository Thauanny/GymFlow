/// Quanto o Gemini "pensa" antes de responder. Mais raciocínio = escolhas um
/// pouco mais cuidadosas, porém bem mais lentas e gastando mais da cota grátis.
/// No Gemini 3 o padrão do modelo é pensar MUITO, o que é lento sem ganho
/// para montar treino; por isso o app usa "mínimo" por padrão.
enum GeminiThinking {
  minimal('Mínimo', 'Mais rápido e gasta menos cota. Recomendado.'),
  low('Baixo', 'Um pouco mais cuidadoso; ~1,5–2× mais lento.'),
  medium('Médio', 'Considera melhor lesões e preferências; ~2–4× mais lento.'),
  high('Alto', 'Máximo cuidado; pode levar vários minutos e gasta muita cota.'),
  auto('Padrão do modelo', 'O modelo decide. No Gemini 3 costuma ser "alto".');

  final String label;
  final String note;
  const GeminiThinking(this.label, this.note);

  static GeminiThinking parse(String? v) => GeminiThinking.values.firstWhere(
    (x) => x.name == v,
    orElse: () => GeminiThinking.minimal,
  );
}

/// Formatos de raciocínio a tentar para [model], do mais provável ao mais
/// seguro. Cada versão aceita um formato (2.x: `thinkingBudget`; 3+ e
/// apelidos "-latest": `thinkingLevel`) e mandar o errado dá erro 400.
/// `null` = sem ajuste (deixa o modelo decidir).
List<Map<String, dynamic>?> geminiThinkingOptions(
  String model,
  GeminiThinking level,
) {
  if (level == GeminiThinking.auto) return [null];
  final major = int.tryParse(
    RegExp(r'gemini-(\d+)').firstMatch(model)?.group(1) ?? '',
  );
  final pro = model.contains('pro');
  final budget = <String, dynamic>{
    'thinkingBudget': switch (level) {
      GeminiThinking.minimal => pro ? 128 : 0, // Pro não aceita desligar
      GeminiThinking.low => 1024,
      GeminiThinking.medium => 4096,
      _ => -1, // alto: dinâmico
    },
  };
  if (major != null && major < 3) return [budget, null];
  // O Pro não aceita "minimal".
  final name = level == GeminiThinking.minimal && pro ? 'low' : level.name;
  return [
    {'thinkingLevel': name},
    if (level == GeminiThinking.minimal && !pro) {'thinkingLevel': 'low'},
    if (level == GeminiThinking.medium) {'thinkingLevel': 'high'},
    budget,
    null,
  ];
}
