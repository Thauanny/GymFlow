import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;

import 'gemini_errors.dart';
import 'gemini_thinking.dart';
import 'model_chain.dart';
import 'retry.dart';

const _base = 'https://generativelanguage.googleapis.com/v1beta';

/// Apelidos que o Google mantém apontando para o Flash atual: não quebram
/// quando um modelo é desligado. Ambos estão no plano GRATUITO.
const geminiDefaultModels = ['gemini-flash-latest', 'gemini-flash-lite-latest'];

/// Modelo de embeddings (grátis com a chave do AI Studio).
const geminiEmbeddingModel = 'gemini-embedding-001';
/// 512 (de até 3072): qualidade quase igual e cache 6× menor no navegador.
const geminiEmbeddingDims = 512;

/// Pedidos por lote do `batchEmbedContents` (o máximo da API é 100).
const geminiEmbedBatch = 100;

const _skip = [
  'embedding',
  'imagen',
  'veo',
  'tts',
  'image',
  'live',
  'audio',
  'robotics',
  'computer-use',
  'aqa',
  'learnlm',
  'gemma',
];

/// Só Flash/Flash-Lite entram no plano grátis; Pro exige faturamento.
bool isFreeGeminiModel(String model) =>
    model.contains('flash') && !_skip.any(model.contains);

/// Cliente da API do Gemini no plano grátis: retry com backoff, espera do
/// limite por minuto, troca de modelo quando a cota de um acaba e ajuste de
/// "pensamento" mínimo (mais rápido e gasta menos cota).
class GeminiClient {
  final http.Client _http;
  final String apiKey;

  /// Modelo preferido pelo usuário (nulo = apelidos padrão).
  final String? preferredModel;

  /// Quanto o modelo "pensa" (escolhido nas configurações).
  final GeminiThinking thinking;
  final Sleeper sleep;
  final void Function(String msg)? log;
  final DateTime Function() clock;

  GeminiClient(
    this.apiKey, {
    http.Client? client,
    this.preferredModel,
    this.thinking = GeminiThinking.minimal,
    this.sleep = realSleep,
    this.log,
    this.clock = DateTime.now,
  }) : _http = client ?? http.Client();

  List<String> get models => [
    if (preferredModel != null && preferredModel!.trim().isNotEmpty)
      preferredModel!.trim(),
    for (final m in geminiDefaultModels)
      if (m != preferredModel) m,
  ];

  // ---------------------------------------------------------------- HTTP

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> body, {
    String? model,
    Duration timeout = const Duration(seconds: 60),
  }) async {
    http.Response r;
    try {
      r = await _http
          .post(
            Uri.parse('$_base/$path'),
            headers: {
              'x-goog-api-key': apiKey,
              'content-type': 'application/json',
            },
            body: jsonEncode(body),
          )
          .timeout(timeout);
    } catch (e) {
      throw GeminiHttpException(null, '$e', model: model);
    }
    if (r.statusCode < 200 || r.statusCode >= 300) {
      throw GeminiHttpException(
        r.statusCode,
        r.body,
        retryAfter: r.headers['retry-after'],
        model: model,
      );
    }
    return jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
  }

  /// Modelos grátis da conta (Flash), do mais novo ao mais antigo.
  Future<List<String>> listFreeModels() async {
    http.Response r;
    try {
      r = await _http
          .get(
            Uri.parse('$_base/models?pageSize=200'),
            headers: {'x-goog-api-key': apiKey},
          )
          .timeout(const Duration(seconds: 20));
    } catch (e) {
      throw GeminiHttpException(null, '$e');
    }
    if (r.statusCode != 200) throw GeminiHttpException(r.statusCode, r.body);
    final out = <String>[];
    for (final m in (jsonDecode(r.body)['models'] as List? ?? const [])) {
      final methods = (m['supportedGenerationMethods'] as List?) ?? const [];
      final id = (m['name'] as String).replaceFirst('models/', '');
      if (!methods.contains('generateContent') || !id.startsWith('gemini-')) {
        continue;
      }
      if (isFreeGeminiModel(id)) out.add(id);
    }
    double ver(String n) =>
        double.tryParse(
          RegExp(r'(\d+(?:\.\d+)?)').firstMatch(n)?.group(1) ?? '',
        ) ??
        0;
    int preview(String n) => n.contains('preview') || n.contains('exp') ? 1 : 0;
    out.sort((a, b) {
      final p = preview(a).compareTo(preview(b));
      return p != 0 ? p : ver(b).compareTo(ver(a));
    });
    return out;
  }

  List<String>? _more;
  Future<List<String>> _moreModels() async =>
      _more ??= await listFreeModels().catchError((_) => <String>[]);

  // ------------------------------------------------------------ "Pensamento"

  /// Formato aceito por modelo e nível (índice em [geminiThinkingOptions]).
  static final _thinkingWorked = <String, int>{};

  static bool _thinkingRejected(GeminiHttpException e) {
    if (e.status != 400) return false;
    final l = e.body.toLowerCase();
    return l.contains('think') || l.contains('reason');
  }

  Future<Map<String, dynamic>> _withThinking(
    String model,
    Future<Map<String, dynamic>> Function(Map<String, dynamic>? t) call,
  ) async {
    final opts = geminiThinkingOptions(model, thinking);
    final key = '$model|${thinking.name}';
    for (
      var i = (_thinkingWorked[key] ?? 0).clamp(0, opts.length - 1);
      ;
      i++
    ) {
      try {
        final r = await call(opts[i]);
        _thinkingWorked[key] = i;
        return r;
      } on GeminiHttpException catch (e) {
        if (i < opts.length - 1 && _thinkingRejected(e)) continue;
        rethrow;
      }
    }
  }

  // ------------------------------------------------------------------ Texto

  /// Pede uma resposta em JSON. Troca de modelo no limite, refaz em erros
  /// temporários e devolve o JSON já decodificado.
  Future<Object?> generateJson({
    required String system,
    required String user,
    Map<String, dynamic>? schema,
    double temperature = .4,
  }) async {
    final res = await withModelChain(
      models: models,
      more: _moreModels,
      log: log,
      clock: clock,
      call: (m) => retrying(
        () => _withThinking(
          m,
          (thinking) => _post('models/$m:generateContent', {
            'systemInstruction': {
              'parts': [
                {'text': system},
              ],
            },
            'contents': [
              {
                'role': 'user',
                'parts': [
                  {'text': user},
                ],
              },
            ],
            'generationConfig': {
              'responseMimeType': 'application/json',
              'responseSchema': ?schema,
              'temperature': temperature,
              'thinkingConfig': ?thinking,
            },
          }, model: m),
        ),
        sleep: sleep,
        log: log,
      ),
    );
    final text = _textOf(res);
    if (text.isEmpty) {
      throw const GeminiException('O Gemini não devolveu resposta.');
    }
    try {
      return jsonDecode(_stripFence(text));
    } catch (_) {
      throw const GeminiException('O Gemini respondeu num formato inválido.');
    }
  }

  static String _textOf(Map<String, dynamic> r) {
    final cands = r['candidates'];
    if (cands is! List || cands.isEmpty) return '';
    final parts = (cands[0]['content']?['parts'] as List?) ?? const [];
    return [
      for (final p in parts)
        if (p is Map && p['thought'] != true) p['text'] ?? '',
    ].join().trim();
  }

  static String _stripFence(String s) {
    final m = RegExp(r'^```(?:json)?\s*([\s\S]*?)\s*```$').firstMatch(s);
    return m == null ? s : m.group(1)!;
  }

  // ------------------------------------------------------------- Embeddings

  /// Vetores normalizados (produto escalar = similaridade do cosseno).
  /// [query]: o texto é a busca (o objetivo); senão, um documento (exercício).
  Future<List<List<double>>> embed(
    List<String> texts, {
    bool query = false,
  }) async {
    final out = <List<double>>[];
    for (var i = 0; i < texts.length; i += geminiEmbedBatch) {
      final part = texts.sublist(
        i,
        math.min(i + geminiEmbedBatch, texts.length),
      );
      final r = await retrying(
        () => _post(
          'models/$geminiEmbeddingModel:batchEmbedContents',
          {
            'requests': [
              for (final t in part)
                {
                  'model': 'models/$geminiEmbeddingModel',
                  'content': {
                    'parts': [
                      {'text': t},
                    ],
                  },
                  'taskType': query ? 'RETRIEVAL_QUERY' : 'RETRIEVAL_DOCUMENT',
                  'outputDimensionality': geminiEmbeddingDims,
                },
            ],
          },
          model: geminiEmbeddingModel,
        ),
        sleep: sleep,
        log: log,
      );
      for (final e in (r['embeddings'] as List)) {
        out.add(normalized((e['values'] as List).cast<num>()));
      }
    }
    return out;
  }

  /// Testa a chave com uma chamada barata (lista de modelos).
  Future<void> check() async {
    try {
      await listFreeModels();
    } on GeminiHttpException catch (e) {
      if (e.status == 400 || e.status == 401 || e.status == 403) {
        throw const GeminiException(
          'Chave recusada pelo Google. Confira se copiou a chave inteira do AI Studio.',
        );
      }
      throw GeminiException(
        'Não foi possível falar com o Gemini (${e.status ?? 'sem conexão'}).',
      );
    }
  }

  void close() => _http.close();
}

List<double> normalized(List<num> v) {
  var n = 0.0;
  for (final x in v) {
    n += x * x;
  }
  n = math.sqrt(n);
  return [for (final x in v) n == 0 ? 0.0 : x / n];
}

double dot(List<double> a, List<double> b) {
  final n = math.min(a.length, b.length);
  var s = 0.0;
  for (var i = 0; i < n; i++) {
    s += a[i] * b[i];
  }
  return s;
}
