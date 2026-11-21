import '../../core/utils/format.dart';
import '../../core/utils/run_format.dart';
import '../../models/run.dart';
import '../training/workout_text.dart' show appLink;

/// Resumo da corrida para o WhatsApp (só caracteres comuns, sem emojis).
String runToText(RunEntry r) {
  final b = StringBuffer();
  b.writeln('*CORRIDA · ${formatDate(r.date)}*');
  b.writeln('${formatKm(r.km)} km em ${formatRunTime(r.seconds)}');
  final pace = r.paceSecPerKm;
  if (pace != null) b.writeln('Ritmo médio: ${formatPace(pace)} /km');
  b.writeln('Tipo: ${runTypes[r.type] ?? r.type}');
  final sp = r.splitSeconds;
  if (sp.isNotEmpty) {
    b.writeln(
      'Parciais: ${[for (var i = 0; i < sp.length; i++) 'km ${i + 1} ${formatPace(sp[i].toDouble())}'].join(' · ')}',
    );
  }
  if (r.notes.isNotEmpty) b.writeln('_${r.notes}_');
  b.writeln('\n_Registrado no GymFlow_ · $appLink');
  return b.toString().trimRight();
}

/// Aviso falado ao completar um km: "3 quilômetros. Ritmo: 5 minutos e 42
/// segundos."
String splitSpeech(int km, int seconds) {
  final m = seconds ~/ 60, s = seconds % 60;
  final dist = km == 1 ? '1 quilômetro' : '$km quilômetros';
  final min = m == 1 ? '1 minuto' : '$m minutos';
  final sec = s == 0 ? '' : ' e ${s == 1 ? '1 segundo' : '$s segundos'}';
  return '$dist. Ritmo: $min$sec.';
}

/// Explica uma ocorrência da gravação para o histórico.
String runEventText(RunEvent e) {
  final when = 'aos ${formatRunTime(e.atSec)}';
  final dur = e.seconds < 60
      ? '${e.seconds} s'
      : '${(e.seconds / 60).round()} min';
  if (e.kind == RunEvent.offline) {
    return 'Sem internet por $dur ($when): o mapa não carregou as ruas na '
        'hora, mas o trajeto foi gravado normalmente.';
  }
  final part = e.meters > 0
      ? 'o trecho de ${formatKm(e.meters / 1000)} km entrou em linha reta'
      : 'o deslocamento desse trecho ficou fora da distância';
  return 'GPS parado por $dur ($when), por tela apagada ou outro app '
      'aberto: $part.';
}
