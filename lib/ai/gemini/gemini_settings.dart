import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:http/http.dart' as http;

import '../../data/storage/key_value_store.dart';
import 'gemini_client.dart';
import 'gemini_errors.dart';
import 'gemini_thinking.dart';

/// Chaves do Gemini no armazenamento local. Ficam FORA do backup
/// (ver `backupKeys`): a chave de API não deve sair do aparelho.
const geminiKeyKey = 'gemini_key';
const geminiOnKey = 'gemini_on';
const geminiModelKey = 'gemini_model';
const geminiThinkingKey = 'gemini_thinking';

class GeminiSettingsState {
  final String apiKey;
  final bool enabled;
  final String? model;
  final GeminiThinking thinking;
  final bool checking;
  final String message;
  final bool ok;

  const GeminiSettingsState({
    this.apiKey = '',
    this.enabled = false,
    this.model,
    this.thinking = GeminiThinking.minimal,
    this.checking = false,
    this.message = '',
    this.ok = false,
  });

  bool get hasKey => apiKey.isNotEmpty;

  /// A IA do Google está pronta para uso na geração.
  bool get active => enabled && hasKey;

  /// "AIza...k3Xp" para mostrar sem expor a chave.
  String get maskedKey => apiKey.length < 10
      ? apiKey
      : '${apiKey.substring(0, 4)}...${apiKey.substring(apiKey.length - 4)}';

  GeminiSettingsState copyWith({
    String? apiKey,
    bool? enabled,
    String? model,
    bool clearModel = false,
    GeminiThinking? thinking,
    bool? checking,
    String? message,
    bool? ok,
  }) => GeminiSettingsState(
    apiKey: apiKey ?? this.apiKey,
    enabled: enabled ?? this.enabled,
    model: clearModel ? null : (model ?? this.model),
    thinking: thinking ?? this.thinking,
    checking: checking ?? this.checking,
    message: message ?? this.message,
    ok: ok ?? this.ok,
  );
}

/// Chave de API do Gemini (plano grátis do Google AI Studio) e se a IA está
/// ligada. Cria o [GeminiClient] usado pelos embeddings e pela montagem.
class GeminiSettingsCubit extends Cubit<GeminiSettingsState> {
  final KeyValueStore _store;
  final http.Client? _httpClient;

  GeminiSettingsCubit(this._store, {http.Client? httpClient})
    : _httpClient = httpClient,
      super(const GeminiSettingsState());

  void load() {
    final key = _store.getString(geminiKeyKey) ?? '';
    final model = _store.getString(geminiModelKey);
    emit(
      GeminiSettingsState(
        apiKey: key,
        enabled: key.isNotEmpty && _store.getString(geminiOnKey) != '0',
        model: model == null || model.isEmpty ? null : model,
        thinking: GeminiThinking.parse(_store.getString(geminiThinkingKey)),
      ),
    );
  }

  /// Cliente pronto para uso; nulo se a IA estiver desligada ou sem chave.
  GeminiClient? client({void Function(String)? log}) => state.active
      ? GeminiClient(
          state.apiKey,
          client: _httpClient,
          preferredModel: state.model,
          thinking: state.thinking,
          log: log,
        )
      : null;

  /// Salva a chave e testa com o Google. Chave vazia remove.
  Future<void> saveKey(String raw) async {
    final key = raw.trim();
    if (key.isEmpty) return removeKey();
    emit(state.copyWith(checking: true, message: 'Testando a chave...'));
    try {
      await GeminiClient(key, client: _httpClient).check();
      await _store.setString(geminiKeyKey, key);
      await _store.remove(geminiOnKey);
      emit(
        state.copyWith(
          apiKey: key,
          enabled: true,
          checking: false,
          ok: true,
          message: 'Chave válida. A IA do Google já está ligada.',
        ),
      );
    } on GeminiException catch (e) {
      emit(state.copyWith(checking: false, ok: false, message: e.message));
    }
  }

  Future<void> removeKey() async {
    await _store.remove(geminiKeyKey);
    await _store.remove(geminiOnKey);
    emit(
      GeminiSettingsState(
        thinking: state.thinking,
        message: 'Chave removida deste aparelho.',
      ),
    );
  }

  Future<void> setEnabled(bool v) async {
    if (!state.hasKey) return;
    await _store.setString(geminiOnKey, v ? '1' : '0');
    emit(state.copyWith(enabled: v, message: ''));
  }

  /// Modelo preferido (nulo = automático: Flash mais recente, grátis).
  Future<void> setModel(String? model) async {
    if (model == null || model.isEmpty) {
      await _store.remove(geminiModelKey);
      emit(state.copyWith(clearModel: true));
    } else {
      await _store.setString(geminiModelKey, model);
      emit(state.copyWith(model: model));
    }
  }

  /// Nível de raciocínio do Gemini (padrão: mínimo).
  Future<void> setThinking(GeminiThinking v) async {
    await _store.setString(geminiThinkingKey, v.name);
    emit(state.copyWith(thinking: v));
  }

  /// Modelos grátis disponíveis para a chave salva.
  Future<List<String>> freeModels() async {
    final c = client();
    if (c == null) return const [];
    try {
      return await c.listFreeModels();
    } catch (_) {
      return const [];
    }
  }
}
