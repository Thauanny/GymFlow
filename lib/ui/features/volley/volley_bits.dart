import 'package:flutter/material.dart';

import '../../../core/theme/app_palette.dart';
import '../../../core/theme/app_text.dart';
import '../../../models/volley.dart';

/// Cor de cada time do dia (na ordem em que foram montados).
Color teamColor(BuildContext context, int index) {
  final tints = context.pal.tints;
  return tints[index % tints.length];
}

/// Etiqueta do nível do jogador. Só o organizador vê o nível, para evitar
/// constrangimento: estas etiquetas não aparecem na ficha do jogador.
class LevelChip extends StatelessWidget {
  final VolleyLevel level;
  final bool short;
  const LevelChip(this.level, {this.short = true, super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final c = p.tints[(level.weight - 1).clamp(0, p.tints.length - 1)];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: c.withValues(alpha: .16),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        short ? level.short : level.label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w800,
          color: c,
        ),
      ),
    );
  }
}

/// Força do time: a soma dos níveis e, quando os times têm tamanhos
/// diferentes, a média (é por ela que a comparação é justa).
class StrengthBar extends StatelessWidget {
  final int strength;
  final double average;
  final double max;
  final bool showAverage;

  const StrengthBar({
    required this.strength,
    required this.average,
    required this.max,
    this.showAverage = false,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Row(
      children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: max <= 0 ? 0 : (strength / max).clamp(0.0, 1.0),
              minHeight: 8,
              backgroundColor: p.cardAlt,
              valueColor: AlwaysStoppedAnimation(p.accent),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Text(
          showAverage
              ? 'força $strength · média ${average.toStringAsFixed(1)}'
              : 'força $strength',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: p.muted,
          ),
        ),
      ],
    );
  }
}

/// Número grande em caixa (placar, vitórias).
class BigNumber extends StatelessWidget {
  final String value, label;
  final Color? color;
  const BigNumber(this.value, this.label, {this.color, super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(value, style: AppText.display(30, color: color ?? p.text)),
        Text(
          label.toUpperCase(),
          style: AppText.eyebrow(p.muted).copyWith(fontSize: 10.5),
        ),
      ],
    );
  }
}

/// Texto curto com o resumo da pelada (modalidade, tamanho e local).
String peladaSubtitle(Pelada p) {
  final size = '${p.teamSize}x${p.teamSize}';
  return [
    p.mode.label,
    size,
    if (p.place.isNotEmpty) p.place,
  ].join(' · ');
}

/// "14 jogadores no 4x4 dão 3 times e 2 reservas".
String teamMathHint(Pelada p) {
  final n = p.present.length;
  if (n == 0) return 'Ninguém marcado como presente ainda.';
  final count = p.teamCount;
  if (count == 0) {
    return '$n ${n == 1 ? 'presente' : 'presentes'}: ainda falta gente para '
        'um time de ${p.teamSize}. Dá para jogar com time incompleto.';
  }
  final left = n - count * p.teamSize;
  final teams = '$count ${count == 1 ? 'time' : 'times'}';
  if (p.reserveMode == ReserveMode.incomplete) {
    return '$n ${n == 1 ? 'presente' : 'presentes'} no ${p.teamSize}x'
        '${p.teamSize}: $teams (um deles incompleto, se precisar).';
  }
  if (left <= 0) {
    return '$n presentes no ${p.teamSize}x${p.teamSize}: $teams, sem reserva.';
  }
  return '$n presentes no ${p.teamSize}x${p.teamSize}: $teams e $left '
      '${left == 1 ? 'reserva' : 'reservas'}.';
}
