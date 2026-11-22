import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import '../data/storage/key_value_store.dart';
import '../models/exercise.dart';
import 'gemini/gemini_client.dart';
import 'relevance_ranker.dart';

/// Vetores dos exercícios, guardados no aparelho (não entram no backup).
const geminiEmbeddingsKey = 'gemini_embeddings';

/// Ranqueia exercícios pelo SIGNIFICADO do objetivo com os embeddings do
/// Gemini (`gemini-embedding-001`, multilíngue: entende o texto em português
/// sem tradução). Os vetores do catálogo são calculados uma vez e guardados;
/// depois, cada geração gasta só 1 pedido (o do objetivo).
class GeminiRanker implements RelevanceRanker {
  final GeminiClient Function() _client;
  final KeyValueStore _store;
  final RelevanceRanker _fallback;

  /// Avisado quando o Gemini falha e o ranqueador reserva assume.
  final void Function(Object error)? onFallback;

  Map<String, Int8List>? _cache;

  GeminiRanker(
    this._client,
    this._store, {
    RelevanceRanker? fallback,
    this.onFallback,
  }) : _fallback = fallback ?? KeywordRanker();

  @override
  bool get usesModel => true;

  static String _docText(Exercise e) =>
      'Exercise: ${e.name}. Primary muscles: ${e.primary.join(', ')}. '
      'Secondary: ${e.secondary.join(', ')}. Type: ${e.category}, '
      '${e.mechanic ?? ''}. Equipment: ${e.equipKey}. Level: ${e.level}.';

  /// A chave do cache inclui modelo, dimensão e o texto: se algo mudar, o
  /// vetor é recalculado.
  static String _cacheId(Exercise e) =>
      '${e.id}#${_docText(e).hashCode.toRadixString(36)}';

  Map<String, Int8List> _load() {
    if (_cache != null) return _cache!;
    final out = <String, Int8List>{};
    final m = _store.readMap(geminiEmbeddingsKey);
    if (m['v'] == '$geminiEmbeddingModel@$geminiEmbeddingDims') {
      for (final e in ((m['e'] as Map?) ?? const {}).entries) {
        try {
          out[e.key as String] = Int8List.fromList(
            base64Decode(e.value as String),
          );
        } catch (_) {}
      }
    }
    return _cache = out;
  }

  Future<void> _save() async {
    try {
      await _store.writeMap(geminiEmbeddingsKey, {
        'v': '$geminiEmbeddingModel@$geminiEmbeddingDims',
        'e': {
          for (final e in _cache!.entries)
            e.key: base64Encode(Uint8List.view(e.value.buffer)),
        },
      });
    } catch (_) {
      // armazenamento cheio: segue só com o cache em memória
    }
  }

  /// Vetor normalizado → int8 (-127..127): 4× menor, perda desprezível.
  static Int8List quantize(List<double> v) => Int8List.fromList([
    for (final x in v) (x * 127).round().clamp(-127, 127),
  ]);

  static List<double> dequantize(Int8List v) => [for (final x in v) x / 127];

  @override
  Future<Map<String, double>> scores(
    String goalText,
    List<Exercise> pool, {
    void Function(double progress)? onProgress,
  }) async {
    if (goalText.trim().isEmpty || pool.isEmpty) return {};
    try {
      final client = _client();
      final cache = _load();
      final missing = [
        for (final e in pool)
          if (!cache.containsKey(_cacheId(e))) e,
      ];
      for (var i = 0; i < missing.length; i += geminiEmbedBatch) {
        final chunk = missing.skip(i).take(geminiEmbedBatch).toList();
        final vecs = await client.embed([for (final e in chunk) _docText(e)]);
        for (var j = 0; j < chunk.length; j++) {
          cache[_cacheId(chunk[j])] = quantize(vecs[j]);
        }
        onProgress?.call(min(1, (i + chunk.length) / missing.length));
      }
      if (missing.isNotEmpty) await _save();
      final q = (await client.embed([goalText.trim()], query: true)).first;
      return normalizeScores({
        for (final e in pool) e.id: dot(q, dequantize(cache[_cacheId(e)]!)),
      });
    } catch (e) {
      onFallback?.call(e);
      return _fallback.scores(goalText, pool, onProgress: onProgress);
    }
  }
}

/// Reescala para 0..1 (o mais parecido = 1).
Map<String, double> normalizeScores(Map<String, double> raw) {
  if (raw.isEmpty) return raw;
  final lo = raw.values.reduce(min);
  final hi = raw.values.reduce(max);
  final span = hi - lo;
  if (span == 0) return {for (final k in raw.keys) k: 0};
  return {for (final e in raw.entries) e.key: (e.value - lo) / span};
}
