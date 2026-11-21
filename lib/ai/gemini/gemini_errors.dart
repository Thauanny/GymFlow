/// Resposta de erro da API do Gemini (status HTTP != 2xx) ou falha de rede.
class GeminiHttpException implements Exception {
  /// Código HTTP; nulo = sem resposta (rede caiu, demorou demais).
  final int? status;
  final String body;

  /// Cabeçalho `retry-after`, quando veio.
  final String? retryAfter;

  /// Modelo chamado (para saber qual cota estourou).
  final String? model;

  const GeminiHttpException(
    this.status,
    this.body, {
    this.retryAfter,
    this.model,
  });

  /// Erro temporário (500/503/504, sem resposta): merece nova tentativa.
  bool get transient =>
      status == null || status == 500 || status == 503 || status == 504;

  @override
  String toString() => 'Gemini ${status ?? 'sem resposta'}: $body';
}

/// Erro para mostrar ao usuário (chave inválida, resposta estranha...).
class GeminiException implements Exception {
  final String message;
  const GeminiException(this.message);
  @override
  String toString() => message;
}

/// Todos os modelos grátis estão no limite de uso.
class GeminiQuotaException extends GeminiException {
  final DateTime? resetAt;
  final bool daily;
  const GeminiQuotaException(super.message, {this.resetAt, this.daily = false});
}
