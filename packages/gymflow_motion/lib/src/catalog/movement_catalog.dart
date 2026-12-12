import '../analysis/movement_profile.dart';
import '../analysis/profiles/hold_gait_profiles.dart';
import '../analysis/profiles/lower_profiles.dart';
import '../analysis/profiles/pull_profiles.dart';
import '../analysis/profiles/push_profiles.dart';

/// Todos os perfis disponíveis, na ordem em que aparecem na tela.
const allProfiles = <MovementProfile>[
  pushUpProfile,
  benchPressProfile,
  overheadPressProfile,
  squatProfile,
  lungeProfile,
  hipHingeProfile,
  hipThrustProfile,
  rowProfile,
  curlProfile,
  plankProfile,
  walkProfile,
  runProfile,
];

/// Liga exercícios do catálogo (ids da free-exercise-db) aos perfis de
/// análise. Primeiro o mapa explícito; depois uma heurística pelo nome
/// (só para flexão e agachamento, onde as variações são parecidas).
/// Exercícios sem perfil retornam null ("análise ainda não disponível").
class MovementCatalog {
  final Map<String, MovementProfile> profiles;
  final Map<String, String> explicit;

  const MovementCatalog({required this.profiles, required this.explicit});

  static final standard = MovementCatalog(
    profiles: {for (final p in allProfiles) p.id: p},
    explicit: _explicit,
  );

  /// Nomes que parecem o padrão mas têm outra mecânica.
  static final _excluded = RegExp(
    r'hack|machine|smith|jump|pistol|split|sissy|handstand|clock|plyo|depth|'
    r'single|one.?arm|suspended|ball|side.?plank|kettlebell_turkish',
    caseSensitive: false,
  );

  MovementProfile? resolve(String exerciseId, {String? name}) {
    final key = explicit[exerciseId];
    if (key != null) return profiles[key];

    final n = (name ?? exerciseId).toLowerCase();
    if (_excluded.hasMatch(n)) return null;
    if (RegExp(r'push.?up').hasMatch(n)) return profiles['push_up'];
    if (n.contains('squat')) return profiles['squat'];
    return null;
  }

  bool supports(String exerciseId, {String? name}) =>
      resolve(exerciseId, name: name) != null;
}

const _explicit = <String, String>{
  // flexão
  'Pushups': 'push_up',
  'Push-Up_Wide': 'push_up',
  'Push-Ups_-_Close_Triceps_Position': 'push_up',
  'Push-Ups_With_Feet_Elevated': 'push_up',
  'Incline_Push-Up': 'push_up',
  'Incline_Push-Up_Medium': 'push_up',
  'Incline_Push-Up_Wide': 'push_up',
  'Incline_Push-Up_Close-Grip': 'push_up',
  'Decline_Push-Up': 'push_up',
  // supino
  'Barbell_Bench_Press_-_Medium_Grip': 'bench_press',
  'Bench_Press_-_Powerlifting': 'bench_press',
  'Close-Grip_Barbell_Bench_Press': 'bench_press',
  'Wide-Grip_Barbell_Bench_Press': 'bench_press',
  'Dumbbell_Bench_Press': 'bench_press',
  'Dumbbell_Bench_Press_with_Neutral_Grip': 'bench_press',
  'Barbell_Incline_Bench_Press_-_Medium_Grip': 'bench_press',
  'Decline_Barbell_Bench_Press': 'bench_press',
  'Decline_Dumbbell_Bench_Press': 'bench_press',
  // desenvolvimento
  'Standing_Military_Press': 'overhead_press',
  'Barbell_Shoulder_Press': 'overhead_press',
  'Dumbbell_Shoulder_Press': 'overhead_press',
  'Two-Arm_Kettlebell_Military_Press': 'overhead_press',
  // agachamento
  'Bodyweight_Squat': 'squat',
  'Barbell_Squat': 'squat',
  'Barbell_Full_Squat': 'squat',
  'Front_Barbell_Squat': 'squat',
  'Goblet_Squat': 'squat',
  'Dumbbell_Squat': 'squat',
  'Box_Squat': 'squat',
  'Chair_Squat': 'squat',
  'Narrow_Stance_Squats': 'squat',
  // afundo
  'Barbell_Lunge': 'lunge',
  'Barbell_Walking_Lunge': 'lunge',
  'Bodyweight_Walking_Lunge': 'lunge',
  'Dumbbell_Lunges': 'lunge',
  'Dumbbell_Rear_Lunge': 'lunge',
  'Split_Squats': 'lunge',
  'Split_Squat_with_Dumbbells': 'lunge',
  'Elevated_Back_Lunge': 'lunge',
  // dobradiça de quadril
  'Romanian_Deadlift': 'hip_hinge',
  'Romanian_Deadlift_from_Deficit': 'hip_hinge',
  'Stiff-Legged_Barbell_Deadlift': 'hip_hinge',
  'Stiff-Legged_Dumbbell_Deadlift': 'hip_hinge',
  'Good_Morning': 'hip_hinge',
  'Stiff_Leg_Barbell_Good_Morning': 'hip_hinge',
  // extensão de quadril
  'Barbell_Hip_Thrust': 'hip_thrust',
  'Barbell_Glute_Bridge': 'hip_thrust',
  'Butt_Lift_Bridge': 'hip_thrust',
  // remada
  'Bent_Over_Barbell_Row': 'row',
  'Bent_Over_Two-Dumbbell_Row': 'row',
  'Bent_Over_Two-Dumbbell_Row_With_Palms_In': 'row',
  'Reverse_Grip_Bent-Over_Rows': 'row',
  // rosca
  'Barbell_Curl': 'curl',
  'Dumbbell_Bicep_Curl': 'curl',
  'Dumbbell_Alternate_Bicep_Curl': 'curl',
  'Hammer_Curls': 'curl',
  'Alternate_Hammer_Curl': 'curl',
  'EZ-Bar_Curl': 'curl',
  'Close-Grip_EZ_Bar_Curl': 'curl',
  'Close-Grip_Standing_Barbell_Curl': 'curl',
  // isométrico
  'Plank': 'plank',
};
