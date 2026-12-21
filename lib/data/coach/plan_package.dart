import 'dart:convert';

import '../../models/workout.dart';
import '../storage/key_value_store.dart';

/// Sentido do arquivo trocado entre personal e aluno.
enum PackageKind {
  /// Personal → aluno: o plano pronto para o aluno usar como se fosse dele.
  plan('coach_plan'),

  /// Aluno → personal: o plano atual com cargas, treinos feitos e peso,
  /// para o personal evoluir a partir do que o aluno realmente fez.
  progress('student_progress');

  final String id;
  const PackageKind(this.id);

  static PackageKind? parse(String? v) =>
      PackageKind.values.where((k) => k.id == v).firstOrNull;
}

/// O plano: treinos da semana, dias, academia (equipamentos e aparelhos a
/// evitar), perfil, divisão por dia e o ciclo de evolução.
const planPackageKeys = [
  'workouts',
  'train_days',
  'equip2',
  'dumbbells',
  'avoid_items',
  'profile',
  'day_settings',
  'evolution_cycle',
];

/// O que o aluno devolve além do plano: cargas usadas, treinos feitos, peso e
/// como ele avaliou cada treino.
const progressPackageKeys = [
  ...planPackageKeys,
  'loads',
  'logs',
  'weights',
  'workout_feedback',
];

List<String> packageKeys(PackageKind kind) =>
    kind == PackageKind.plan ? planPackageKeys : progressPackageKeys;

const _formatVersion = 1;

class PackageException implements Exception {
  final String message;
  const PackageException(this.message);
  @override
  String toString() => message;
}

/// Arquivo de treino trocado entre personal e aluno.
class PlanPackage {
  final PackageKind kind;

  /// Id do aluno na lista do personal (liga as idas e vindas do arquivo).
  final String studentId;
  final String studentName;
  final String coachName;
  final DateTime sentAt;

  /// Valores crus por chave: `{'type': 'list'|'string', 'value': ...}`.
  final Map<String, Map<String, dynamic>> data;

  const PlanPackage({
    required this.kind,
    required this.studentId,
    required this.studentName,
    required this.coachName,
    required this.sentAt,
    required this.data,
  });

  /// Treinos do arquivo (para a prévia e para aplicar).
  List<Workout> get workouts {
    final raw = data['workouts']?['value'];
    if (raw is! String) return [];
    return [
      for (final w in jsonDecode(raw) as List)
        Workout.fromJson(w as Map<String, dynamic>),
    ];
  }

  /// Lê o plano (e o progresso, se [kind] for progress) de [store] — que já
  /// deve apontar para o espaço certo (aluno ou a própria pessoa).
  factory PlanPackage.fromStore(
    KeyValueStore store, {
    required PackageKind kind,
    required String studentId,
    required String studentName,
    required String coachName,
    DateTime? now,
  }) {
    final data = <String, Map<String, dynamic>>{};
    for (final key in packageKeys(kind)) {
      final value = store.get(key);
      if (value is List) {
        data[key] = {'type': 'list', 'value': List<String>.from(value)};
      } else if (value is String) {
        data[key] = {'type': 'string', 'value': value};
      }
    }
    // Séries marcadas são da semana de quem enviou: o outro lado começa zerado.
    final ws = store.readList('workouts', Workout.fromJson);
    for (final w in ws) {
      for (final i in [...w.items, ...w.stretches]) {
        i.setsDone = 0;
      }
    }
    data['workouts'] = {
      'type': 'string',
      'value': jsonEncode([for (final w in ws) w.toJson()]),
    };
    return PlanPackage(
      kind: kind,
      studentId: studentId,
      studentName: studentName,
      coachName: coachName,
      sentAt: now ?? DateTime.now(),
      data: data,
    );
  }

  String encode() => const JsonEncoder.withIndent('  ').convert({
    'app': 'gymflow',
    'type': kind.id,
    'version': _formatVersion,
    'sentAt': sentAt.toIso8601String(),
    'student': {'id': studentId, 'name': studentName},
    'coach': coachName,
    'data': data,
  });

  /// Lê e valida um arquivo. Lança [PackageException] se não for válido.
  factory PlanPackage.decode(String content) {
    const notPackage = PackageException(
      'Esse arquivo não é um treino enviado pelo GymFlow.',
    );
    final Map<String, dynamic> file;
    try {
      file = jsonDecode(content) as Map<String, dynamic>;
    } catch (_) {
      throw notPackage;
    }
    if (file['app'] != 'gymflow') throw notPackage;
    final kind = PackageKind.parse(file['type'] as String?);
    if (kind == null) {
      throw file['data'] is Map && file['type'] == null
          ? const PackageException(
              'Esse arquivo é um backup. Para restaurar, use "Importar backup" '
              'em Configurações.',
            )
          : notPackage;
    }
    if ((file['version'] as int? ?? 0) > _formatVersion) {
      throw const PackageException(
        'Esse treino foi enviado por uma versão mais nova do app. '
        'Atualize o GymFlow.',
      );
    }
    final student = file['student'];
    final rawData = file['data'];
    if (student is! Map || student['id'] is! String || rawData is! Map) {
      throw notPackage;
    }
    final allowed = packageKeys(kind);
    final data = <String, Map<String, dynamic>>{};
    for (final e in rawData.entries) {
      final key = e.key as String;
      if (!allowed.contains(key)) continue; // ignora o que não é do plano
      final item = e.value;
      final ok =
          item is Map &&
          ((item['type'] == 'list' && item['value'] is List) ||
              (item['type'] == 'string' && item['value'] is String));
      if (!ok) throw PackageException('Arquivo danificado (item "$key").');
      data[key] = Map<String, dynamic>.from(item);
    }
    final pkg = PlanPackage(
      kind: kind,
      studentId: student['id'] as String,
      studentName: (student['name'] as String?) ?? '',
      coachName: (file['coach'] as String?) ?? '',
      sentAt:
          DateTime.tryParse(file['sentAt'] as String? ?? '') ?? DateTime.now(),
      data: data,
    );
    try {
      if (pkg.workouts.isEmpty) {
        throw const PackageException('Esse arquivo não tem nenhum treino.');
      }
    } on PackageException {
      rethrow;
    } catch (_) {
      throw const PackageException('Arquivo danificado (treinos).');
    }
    return pkg;
  }

  /// Nome sugerido: `gymflow-treino-maria-2026-11-22.json`.
  String get fileName {
    String two(int n) => n.toString().padLeft(2, '0');
    final d = sentAt;
    final what = kind == PackageKind.plan ? 'treino' : 'progresso';
    final who = _slug(studentName);
    return 'gymflow-$what${who.isEmpty ? '' : '-$who'}-'
        '${d.year}-${two(d.month)}-${two(d.day)}.json';
  }

  static String _slug(String s) {
    const from = 'áàâãäéèêëíìîïóòôõöúùûüçñ';
    const to = 'aaaaaeeeeiiiiooooouuuucn';
    final b = StringBuffer();
    for (final ch in s.toLowerCase().split('')) {
      final i = from.indexOf(ch);
      b.write(i >= 0 ? to[i] : ch);
    }
    return b
        .toString()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
  }
}
