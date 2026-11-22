import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/coach/plan_package.dart';
import '../data/storage/key_value_store.dart';
import '../data/storage/scoped_store.dart';
import '../models/student.dart';
import 'workouts_cubit.dart';

const coachStudentsKey = 'coach_students';
const coachNameKey = 'coach_name';
const coachLinkKey = 'coach_link';
const coachActiveKey = 'coach_active';

class CoachState {
  final List<Student> students;

  /// Aluno cujo treino está sendo montado (null = os próprios treinos).
  final String? activeId;

  /// Nome do personal (vai no arquivo para o aluno ver quem mandou).
  final String coachName;

  /// Do lado do aluno: o personal que mandou o treino atual.
  final CoachLink? link;

  const CoachState({
    this.students = const [],
    this.activeId,
    this.coachName = '',
    this.link,
  });

  Student? get active => students.where((s) => s.id == activeId).firstOrNull;

  Student? byId(String id) => students.where((s) => s.id == id).firstOrNull;
}

/// Modo personal: alunos, troca do espaço de trabalho (o app inteiro passa a
/// mostrar e editar os dados do aluno) e a ida e volta dos arquivos de treino.
///
/// - Personal → aluno ([PackageKind.plan]): o aluno recebe o plano e ele passa
///   a ser o plano dele (o anterior vai para o histórico).
/// - Aluno → personal ([PackageKind.progress]): o personal recebe o plano com
///   cargas e treinos feitos, evolui e manda de novo.
class CoachCubit extends Cubit<CoachState> {
  /// Armazenamento sem espaço (chaves do aparelho e de todos os alunos).
  final KeyValueStore _raw;
  final ScopedStore _scoped;
  final WorkoutsCubit _workouts;

  /// Chaves que pertencem a um espaço de trabalho (ver [ScopedStore]).
  final List<String> _workspaceKeys;

  /// Recarrega todos os Blocs do armazenamento (após trocar de espaço).
  final void Function() _reload;
  final DateTime Function() _now;

  CoachCubit(
    this._raw,
    this._scoped,
    this._workouts,
    this._workspaceKeys,
    this._reload, {
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now,
       super(const CoachState());

  /// Lê alunos e o aluno ativo, e aponta o armazenamento para o espaço certo.
  /// Chamado antes dos demais Blocs carregarem.
  void load() {
    final students = _raw.readList(coachStudentsKey, Student.fromJson);
    var active = _raw.getString(coachActiveKey);
    if (active != null && !students.any((s) => s.id == active)) active = null;
    _scoped.use(active);
    final link = _raw.readMap(coachLinkKey);
    emit(
      CoachState(
        students: students,
        activeId: active,
        coachName: _raw.getString(coachNameKey) ?? '',
        link: link.isEmpty ? null : CoachLink.fromJson(link),
      ),
    );
  }

  void _setStudents(List<Student> list) {
    _raw.writeList(coachStudentsKey, list.map((s) => s.toJson()));
    emit(
      CoachState(
        students: list,
        activeId: state.activeId,
        coachName: state.coachName,
        link: state.link,
      ),
    );
  }

  void setCoachName(String name) {
    _raw.setString(coachNameKey, name.trim());
    emit(
      CoachState(
        students: state.students,
        activeId: state.activeId,
        coachName: name.trim(),
        link: state.link,
      ),
    );
  }

  Student addStudent(String name, {String? id}) {
    final s = Student(
      id: id ?? _newId(),
      name: name.trim().isEmpty ? 'Aluno' : name.trim(),
      createdAt: _now(),
    );
    _setStudents([...state.students, s]);
    return s;
  }

  void renameStudent(String id, String name) {
    if (name.trim().isEmpty) return;
    _setStudents([
      for (final s in state.students)
        s.id == id ? s.copyWith(name: name.trim()) : s,
    ]);
  }

  /// Apaga o aluno e todos os dados dele. Se era o ativo, volta para os
  /// próprios treinos.
  Future<void> removeStudent(String id) async {
    if (state.activeId == id) open(null);
    for (final key in _workspaceKeys) {
      await _raw.remove(studentKey(id, key));
    }
    _setStudents([
      for (final s in state.students)
        if (s.id != id) s,
    ]);
  }

  /// Passa a montar o treino de [studentId] (null = voltar aos próprios).
  void open(String? studentId) {
    studentId == null
        ? _raw.remove(coachActiveKey)
        : _raw.setString(coachActiveKey, studentId);
    _scoped.use(studentId);
    emit(
      CoachState(
        students: state.students,
        activeId: studentId,
        coachName: state.coachName,
        link: state.link,
      ),
    );
    _reload();
  }

  /// Quantos treinos o aluno [studentId] tem no espaço dele.
  int workoutCount(String studentId) => ScopedStore.of(
    _raw,
    studentId,
    scoped: _workspaceKeys.contains,
  ).readList('workouts', (j) => j).length;

  // ------------------------------------------------------------ Personal → aluno

  /// Arquivo com o plano do aluno [studentId], pronto para enviar. Null se o
  /// aluno ainda não tem treino.
  PlanPackage? planFor(String studentId) {
    final s = state.byId(studentId);
    if (s == null) return null;
    final pkg = PlanPackage.fromStore(
      ScopedStore.of(_raw, studentId, scoped: _workspaceKeys.contains),
      kind: PackageKind.plan,
      studentId: s.id,
      studentName: s.name,
      coachName: state.coachName,
      now: _now(),
    );
    return pkg.workouts.isEmpty ? null : pkg;
  }

  void markSent(String studentId) => _setStudents([
    for (final s in state.students)
      s.id == studentId ? s.copyWith(sentAt: _now()) : s,
  ]);

  // ------------------------------------------------------------ Aluno → personal

  /// Arquivo com o plano atual da própria pessoa (e cargas, treinos feitos e
  /// peso) para devolver ao personal. [name] é usado quando ainda não há
  /// vínculo com um personal. Null se não há treino.
  PlanPackage? progressForCoach({String? name}) {
    final link = state.link;
    final pkg = PlanPackage.fromStore(
      ScopedStore.of(_raw, null, scoped: _workspaceKeys.contains),
      kind: PackageKind.progress,
      studentId: link?.studentId ?? _newId(),
      studentName: link?.studentName ?? (name ?? '').trim(),
      coachName: link?.coachName ?? '',
      now: _now(),
    );
    return pkg.workouts.isEmpty ? null : pkg;
  }

  // ------------------------------------------------------------------ Receber

  /// Para onde vai um arquivo recebido: plano → os próprios treinos; retorno
  /// de aluno → o espaço desse aluno (null se o aluno não está na lista).
  Student? studentFor(PlanPackage p) =>
      p.kind == PackageKind.progress ? state.byId(p.studentId) : null;

  /// Aplica [p]: o plano do arquivo substitui o atual (que vai para o
  /// histórico) e passa a ser tratado como se a pessoa o tivesse montado.
  /// Retorno de um aluno que não está na lista cria o aluno.
  Future<void> receive(PlanPackage p) async {
    if (p.kind == PackageKind.plan) {
      if (state.activeId != null) open(null);
      await _apply(p, 'Antes do treino do personal');
      final link = CoachLink(
        coachName: p.coachName,
        studentId: p.studentId,
        studentName: p.studentName,
        receivedAt: _now(),
      );
      await _raw.writeMap(coachLinkKey, link.toJson());
      emit(
        CoachState(
          students: state.students,
          activeId: state.activeId,
          coachName: state.coachName,
          link: link,
        ),
      );
    } else {
      final s =
          state.byId(p.studentId) ?? addStudent(p.studentName, id: p.studentId);
      if (state.activeId != s.id) open(s.id);
      await _apply(p, 'Antes do retorno de ${s.name}');
      _setStudents([
        for (final x in state.students)
          x.id == s.id ? x.copyWith(receivedAt: _now()) : x,
      ]);
    }
    _reload();
  }

  Future<void> _apply(PlanPackage p, String archiveLabel) async {
    // Tudo que o arquivo cobre é substituído; o que ele não traz é apagado
    // (ex.: o personal tirou todos os aparelhos a evitar).
    for (final key in packageKeys(p.kind)) {
      if (key == 'workouts') continue;
      final item = p.data[key];
      if (item == null) {
        await _scoped.remove(key);
      } else if (item['type'] == 'list') {
        await _scoped.setStringList(
          key,
          List<String>.from(item['value'] as List),
        );
      } else {
        await _scoped.setString(key, item['value'] as String);
      }
    }
    _workouts.apply(
      remove: _workouts.state.workouts,
      add: p.workouts,
      archiveLabel: archiveLabel,
    );
  }

  String _newId() => _now().microsecondsSinceEpoch.toRadixString(36);
}
