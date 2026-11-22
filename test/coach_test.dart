import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gymflow/data/backup/backup_service.dart';
import 'package:gymflow/data/coach/plan_package.dart';
import 'package:gymflow/data/storage/key_value_store.dart';
import 'package:gymflow/data/storage/scoped_store.dart';
import 'package:gymflow/models/plan_item.dart';
import 'package:gymflow/models/workout.dart';
import 'package:gymflow/state/coach_cubit.dart';
import 'package:gymflow/state/workouts_cubit.dart';

/// Um "aparelho": armazenamento, treinos e o modo personal.
class _Device {
  final raw = MemoryStore();
  late final store = ScopedStore(raw, scoped: isWorkspaceKey);
  late final workouts = WorkoutsCubit(store);
  late final CoachCubit coach;

  _Device() {
    coach = CoachCubit(raw, store, workouts, workspaceKeys, () {
      coach.load();
      workouts.load();
    });
    coach.load();
    workouts.load();
  }
}

Workout _workout(String id, String name, {int day = 1, int done = 0}) =>
    Workout(
      id,
      name,
      [PlanItem('ex_$id', 3, 10, setsDone: done, kg: 20)],
      weekday: day,
      day: 'legs',
    );

void main() {
  test('o treino do aluno fica no espaço dele, sem tocar no do personal', () {
    final d = _Device();
    d.workouts.save(_workout('mine', 'Meu treino'));
    final maria = d.coach.addStudent('Maria');

    d.coach.open(maria.id);
    expect(d.workouts.state.workouts, isEmpty); // espaço novo, vazio
    d.workouts.save(_workout('m1', 'Pernas da Maria'));
    d.store.setStringList('equip2', ['m_legpress']);

    expect(d.raw.getString(studentKey(maria.id, 'workouts')), contains('m1'));
    expect(d.raw.getStringList(studentKey(maria.id, 'equip2')), ['m_legpress']);
    expect(d.raw.getString('workouts'), contains('mine'));
    expect(d.raw.getString('workouts'), isNot(contains('m1')));

    d.coach.open(null);
    expect(d.workouts.state.workouts.single.id, 'mine');
    expect(d.coach.workoutCount(maria.id), 1);
  });

  test('ida e volta: personal envia, aluno usa como dele, devolve e o '
      'personal evolui', () async {
    final coachDevice = _Device();
    coachDevice.coach.setCoachName('João');
    final maria = coachDevice.coach.addStudent('Maria');
    coachDevice.coach.open(maria.id);
    coachDevice.workouts.save(_workout('a', 'Treino A', done: 2));
    coachDevice.store.setStringList('equip2', ['m_legpress', 'b_bench']);
    coachDevice.store.setStringList('train_days', ['1']);
    coachDevice.store.writeMap('loads', {'ex_a': 99}); // não vai no plano

    final sent = coachDevice.coach.planFor(maria.id)!;
    coachDevice.coach.markSent(maria.id);
    expect(sent.fileName, startsWith('gymflow-treino-maria-'));
    expect(coachDevice.coach.state.byId(maria.id)!.sentAt, isNotNull);

    // ---- aparelho da aluna, que já tinha um treino próprio
    final studentDevice = _Device();
    studentDevice.workouts.save(_workout('old', 'Treino antigo'));
    final received = PlanPackage.decode(sent.encode());
    expect(received.kind, PackageKind.plan);
    expect(received.data.containsKey('loads'), isFalse);
    await studentDevice.coach.receive(received);

    final ws = studentDevice.workouts.state;
    expect(ws.workouts.single.name, 'Treino A');
    expect(ws.workouts.single.items.single.setsDone, 0); // começa zerado
    expect(ws.workouts.single.items.single.kg, 20); // carga prescrita vai
    expect(ws.trainDays, {1});
    expect(ws.archive.single.label, 'Antes do treino do personal');
    expect(ws.archive.single.workouts.single.id, 'old');
    // é o plano dela: fica nas chaves próprias, sem prefixo de aluno
    expect(studentDevice.raw.getStringList('equip2'), [
      'm_legpress',
      'b_bench',
    ]);
    expect(studentDevice.coach.state.activeId, isNull);
    expect(studentDevice.coach.state.link!.coachName, 'João');
    expect(studentDevice.coach.state.link!.studentId, maria.id);

    // ---- aluna treina e devolve o progresso
    studentDevice.store.writeMap('loads', {'ex_a': 25});
    studentDevice.store.setString('logs', '[]');
    final back = PlanPackage.decode(
      studentDevice.coach.progressForCoach()!.encode(),
    );
    expect(back.kind, PackageKind.progress);
    expect(back.studentId, maria.id);

    // ---- personal (voltou para os próprios treinos) recebe
    coachDevice.coach.open(null);
    expect(coachDevice.coach.studentFor(back)!.name, 'Maria');
    await coachDevice.coach.receive(back);
    expect(coachDevice.coach.state.activeId, maria.id); // abre a aluna
    expect(coachDevice.store.readMap('loads'), {'ex_a': 25});
    expect(coachDevice.coach.state.byId(maria.id)!.receivedAt, isNotNull);
    expect(
      coachDevice.workouts.state.archive.first.label,
      'Antes do retorno de Maria',
    );
    // os próprios dados do personal não mudaram
    expect(coachDevice.raw.getString('loads'), isNull);
  });

  test('retorno de aluno desconhecido cria o aluno', () async {
    final student = _Device();
    student.workouts.save(_workout('x', 'Treino X'));
    final pkg = PlanPackage.decode(
      student.coach.progressForCoach(name: 'Ana')!.encode(),
    );

    final coach = _Device();
    expect(coach.coach.studentFor(pkg), isNull);
    await coach.coach.receive(pkg);
    expect(coach.coach.state.students.single.name, 'Ana');
    expect(coach.workouts.state.workouts.single.name, 'Treino X');
  });

  test('arquivos inválidos são recusados com mensagem clara', () {
    expect(() => PlanPackage.decode('nada'), throwsA(isA<PackageException>()));
    final backup = jsonEncode({'app': 'gymflow', 'version': 1, 'data': {}});
    expect(
      () => PlanPackage.decode(backup),
      throwsA(
        isA<PackageException>().having(
          (e) => e.message,
          'msg',
          contains('backup'),
        ),
      ),
    );
    final empty = jsonEncode({
      'app': 'gymflow',
      'type': 'coach_plan',
      'version': 1,
      'student': {'id': 'a', 'name': 'A'},
      'data': {
        'workouts': {'type': 'string', 'value': '[]'},
      },
    });
    expect(() => PlanPackage.decode(empty), throwsA(isA<PackageException>()));
  });

  test('aluno sem treino não gera arquivo', () {
    final d = _Device();
    final s = d.coach.addStudent('Bia');
    expect(d.coach.planFor(s.id), isNull);
    expect(d.coach.progressForCoach(name: 'x'), isNull);
  });

  test('excluir aluno apaga os dados dele e volta para os próprios', () async {
    final d = _Device();
    final s = d.coach.addStudent('Caio');
    d.coach.open(s.id);
    d.workouts.save(_workout('c', 'Treino C'));
    await d.coach.removeStudent(s.id);
    expect(d.coach.state.activeId, isNull);
    expect(d.coach.state.students, isEmpty);
    expect(d.raw.getString(studentKey(s.id, 'workouts')), isNull);
  });

  test('backup leva e restaura os alunos', () async {
    final d = _Device();
    final s = d.coach.addStudent('Duda');
    d.coach.open(s.id);
    d.workouts.save(_workout('d', 'Treino D'));
    d.coach.open(null);

    final content = BackupService(d.raw, () {}).export();
    final fresh = MemoryStore();
    await BackupService(fresh, () {}).import(content);
    expect(fresh.getString('coach_students'), contains('Duda'));
    expect(fresh.getString(studentKey(s.id, 'workouts')), contains('Treino D'));
  });

  test('chaves de aluno contam como alteração para o aviso de backup', () {
    expect(isTrackedBackupKey(studentKey('abc', 'workouts')), isTrue);
    expect(isTrackedBackupKey(studentKey('abc', 'theme_mode')), isFalse);
    expect(isTrackedBackupKey('coach_students'), isTrue);
    expect(isWorkspaceKey('coach_students'), isFalse);
    expect(isWorkspaceKey('gemini_key'), isFalse);
  });
}
