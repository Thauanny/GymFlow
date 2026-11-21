import 'package:flutter_test/flutter_test.dart';
import 'package:gymflow/data/equipment/equipment_catalog.dart';
import 'package:gymflow/data/equipment/equipment_matcher.dart';
import 'package:gymflow/state/app_dependencies.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<AppDependencies> deps() async {
    SharedPreferences.setMockInitialValues({});
    return AppDependencies.create();
  }

  test(
    'todo exercício (base + GIFs) pertence a um aparelho do catálogo',
    () async {
      final d = await deps();
      final orphans = d.catalog.state.exercises
          .where((e) => itemForExercise(e) == null)
          .toList();
      expect(
        orphans.map((e) => '${e.name} [${e.equipKey}]').toList(),
        isEmpty,
        reason: 'exercícios sem aparelho nunca seriam sugeridos',
      );
    },
  );

  test(
    'cada exercício está em um único aparelho e nenhum aparelho fica vazio',
    () async {
      final d = await deps();
      final all = d.catalog.state.exercises;
      final counts = {for (final it in equipItems) it.id: 0};
      for (final e in all) {
        final owners = equipItems.where((i) => itemMatches(i, e)).toList();
        expect(
          owners.length,
          1,
          reason: '${e.name}: ${owners.map((o) => o.id)}',
        );
        counts[owners.single.id] = counts[owners.single.id]! + 1;
      }
      final empty = [
        for (final e in counts.entries)
          if (e.value == 0) e.key,
      ];
      expect(empty, isEmpty);
    },
  );

  test('não existe categoria "Outros...": nomes dizem o que o aparelho é', () {
    for (final it in equipItems) {
      expect(it.rest, isFalse, reason: it.id);
      expect(
        RegExp(r'^(Outros?|Outras?|Demais)\b').hasMatch(it.label),
        isFalse,
        reason: it.label,
      );
    }
  });

  test(
    'com todos os equipamentos, todos os exercícios ficam disponíveis',
    () async {
      final d = await deps();
      d.equipment.setAll({for (final i in equipItems) i.id});
      expect(
        d.equipment.state.draftAvailable.length,
        d.catalog.state.exercises.length,
      );
    },
  );

  group('puxador e remada baixa (polia)', () {
    Future<Map<String, String?>> owners(List<String> names) async {
      final d = await deps();
      return {
        for (final n in names)
          n: itemForExercise(
            d.catalog.state.exercises.firstWhere((e) => e.name == n),
          )?.id,
      };
    }

    test('puxadas e remadas sentadas ficam no cartão da estação', () async {
      final o = await owners([
        'Wide-Grip Lat Pulldown',
        'Close-Grip Front Lat Pulldown',
        'V-Bar Pulldown',
        'Underhand Cable Pulldowns',
        'Seated Cable Rows',
        'cable seated wide-grip row',
        'cable reverse-grip straight back seated high row',
      ]);
      expect(o.values.toSet(), {'m_lat_row'}, reason: '$o');
    });

    test(
      'crossover, em pé, ajoelhado e braço estendido continuam na polia',
      () async {
        final o = await owners([
          'Straight-Arm Pulldown',
          'Rope Straight-Arm Pulldown',
          'Cable Crossover Lateral Pulldown',
          'Kneeling High Pulley Row',
          'cable standing row (v-bar)',
        ]);
        expect(o.values.toSet(), {'c_back'}, reason: '$o');
        // "pulldown" de bíceps não vira costas
        final b = await owners(['cable standing pulldown (with rope)']);
        expect(b.values.single, 'c_biceps');
      },
    );

    test('quem tinha "Costas na polia" ganha o cartão novo uma vez', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.equip2': ['c_back'],
      });
      final d = await AppDependencies.create();
      expect(d.equipment.state.saved, containsAll(['c_back', 'm_lat_row']));
      // desmarcou e salvou: não volta sozinho ao reabrir
      d.equipment.setAll({'c_back'});
      d.equipment.save();
      d.equipment.load();
      expect(d.equipment.state.saved, {'c_back'});
    });

    test('backup antigo (ids de antes do agrupamento) também migra', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.equip2': ['c_pull', 'c_row'],
      });
      final d = await AppDependencies.create();
      expect(d.equipment.state.saved, {'c_back', 'm_lat_row'});
    });
  });

  test(
    'revisão visual: cada exercício no aparelho que o GIF/foto mostra',
    () async {
      final d = await deps();
      String? owner(String name) => itemForExercise(
        d.catalog.state.exercises.firstWhere((e) => e.name == name),
      )?.id;
      const expected = {
        // estação sentada (puxador + remada baixa)
        'Wide-Grip Lat Pulldown': 'm_lat_row',
        'One Arm Lat Pulldown': 'm_lat_row',
        'cable rope crossover seated row': 'm_lat_row',
        'cable upper row': 'm_lat_row',
        // puxada entre as duas polias do crossover
        'Full Range-Of-Motion Lat Pulldown': 'c_back',
        'sled 45° leg wide press': 'm_legpress',
        'Machine Bent-Over Row With V-Bar': 'm_tbar',
        // com ajuda de parceiro: não é a máquina assistida
        'assisted lying calves stretch': 'bw_stretch',
        'assisted sit-up': 'bw_core',
        'Lying Windshield Wipers': 'bw_core',
        'assisted pull-up': 'm_assist',
        'assisted triceps dip (kneeling)': 'm_assist',
      };
      expect({for (final n in expected.keys) n: owner(n)}, expected);
    },
  );
}
