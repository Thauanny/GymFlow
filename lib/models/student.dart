/// Aluno de um personal. Os dados de treino dele ficam num espaço próprio do
/// armazenamento (ver `ScopedStore`).
class Student {
  final String id;
  final String name;
  final DateTime createdAt;

  /// Último treino enviado ao aluno / último retorno recebido dele.
  final DateTime? sentAt, receivedAt;

  const Student({
    required this.id,
    required this.name,
    required this.createdAt,
    this.sentAt,
    this.receivedAt,
  });

  Student copyWith({String? name, DateTime? sentAt, DateTime? receivedAt}) =>
      Student(
        id: id,
        name: name ?? this.name,
        createdAt: createdAt,
        sentAt: sentAt ?? this.sentAt,
        receivedAt: receivedAt ?? this.receivedAt,
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'n': name,
    'c': createdAt.toIso8601String(),
    if (sentAt != null) 's': sentAt!.toIso8601String(),
    if (receivedAt != null) 'r': receivedAt!.toIso8601String(),
  };

  factory Student.fromJson(Map<String, dynamic> j) => Student(
    id: j['id'] as String,
    name: j['n'] as String,
    createdAt: DateTime.tryParse(j['c'] as String? ?? '') ?? DateTime.now(),
    sentAt: DateTime.tryParse(j['s'] as String? ?? ''),
    receivedAt: DateTime.tryParse(j['r'] as String? ?? ''),
  );
}

/// Do lado do aluno: quem é o personal que mandou o treino atual.
class CoachLink {
  final String coachName;

  /// Como o personal identifica este aluno (volta no arquivo de retorno).
  final String studentId, studentName;
  final DateTime receivedAt;

  const CoachLink({
    required this.coachName,
    required this.studentId,
    required this.studentName,
    required this.receivedAt,
  });

  Map<String, dynamic> toJson() => {
    'coach': coachName,
    'sid': studentId,
    'student': studentName,
    'at': receivedAt.toIso8601String(),
  };

  static CoachLink? fromJson(Map<String, dynamic> j) {
    final sid = j['sid'];
    if (sid is! String) return null;
    return CoachLink(
      coachName: (j['coach'] as String?) ?? '',
      studentId: sid,
      studentName: (j['student'] as String?) ?? '',
      receivedAt: DateTime.tryParse(j['at'] as String? ?? '') ?? DateTime.now(),
    );
  }
}
