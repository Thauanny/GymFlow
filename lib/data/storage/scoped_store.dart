import 'key_value_store.dart';

/// Prefixo das chaves de um aluno no armazenamento (modo personal).
String studentPrefix(String studentId) => 'st.$studentId.';

/// Chave [key] guardada no espaço do aluno [studentId].
String studentKey(String studentId, String key) =>
    '${studentPrefix(studentId)}$key';

/// Tira o prefixo de aluno de [key] (se houver): `st.abc.workouts` → `workouts`.
String unscopedKey(String key) {
  final m = RegExp(r'^st\.[A-Za-z0-9_-]+\.(.+)$').firstMatch(key);
  return m == null ? key : m.group(1)!;
}

/// Armazenamento com "espaço de trabalho": as chaves de dados de treino
/// ([scoped]) vão para o espaço do aluno ativo; as demais (tema, Gemini,
/// backup...) são do aparelho e ficam sempre iguais. Sem aluno ativo, é o
/// espaço da própria pessoa (as chaves originais, sem prefixo).
class ScopedStore implements KeyValueStore {
  final KeyValueStore _inner;
  final bool Function(String key) _scoped;
  String? _studentId;

  ScopedStore(this._inner, {required bool Function(String key) scoped})
    : _scoped = scoped;

  /// Visão fixa do espaço de [studentId] (null = da própria pessoa).
  ScopedStore.of(
    this._inner,
    String? studentId, {
    required bool Function(String) scoped,
  }) : _scoped = scoped,
       _studentId = studentId;

  /// Aluno cujo espaço está em uso (null = da própria pessoa).
  String? get studentId => _studentId;

  /// Passa a ler e gravar no espaço de [studentId] (null = o próprio).
  void use(String? studentId) => _studentId = studentId;

  String _k(String key) {
    final id = _studentId;
    return id != null && _scoped(key) ? studentKey(id, key) : key;
  }

  @override
  Object? get(String key) => _inner.get(_k(key));
  @override
  String? getString(String key) => _inner.getString(_k(key));
  @override
  List<String>? getStringList(String key) => _inner.getStringList(_k(key));
  @override
  Future<void> setString(String key, String value) =>
      _inner.setString(_k(key), value);
  @override
  Future<void> setStringList(String key, List<String> value) =>
      _inner.setStringList(_k(key), value);
  @override
  Future<void> remove(String key) => _inner.remove(_k(key));
}
