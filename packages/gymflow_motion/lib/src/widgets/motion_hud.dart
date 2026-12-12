import 'package:flutter/material.dart';

import '../analysis/analyzers/motion_analyzer.dart';
import '../analysis/movement_profile.dart';
import '../calibration/view_detector.dart';
import '../reps/rep_counter.dart';

/// Painel "vidro" com o estado ao vivo: fase, contador e métricas.
class MotionHud extends StatelessWidget {
  final MotionSnapshot? snapshot;
  final MovementProfile profile;

  /// Meta de reps (mostra "3 de 8").
  final int? targetReps;
  final Widget? footer;
  final Color background, text, muted, accent, warn, good;

  const MotionHud({
    required this.snapshot,
    required this.profile,
    this.targetReps,
    this.footer,
    this.background = const Color(0xEBF5F2EC),
    this.text = const Color(0xFF2B2B2B),
    this.muted = const Color(0xFF7A7A7A),
    this.accent = const Color(0xFFC0566A),
    this.warn = const Color(0xFFD9822B),
    this.good = const Color(0xFF2E9E5B),
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final s = snapshot;
    final p = profile;
    final status = switch ((s, p)) {
      (null, _) => 'Preparando',
      (final s?, _) when !s.tracking => 'Ajuste o enquadramento',
      (final s?, RepProfile() && final rp) => rp.phaseLabel(s.phase),
      (final s?, HoldProfile()) => s.inPosition ? 'Segurando' : 'Posicione-se',
      (_, GaitProfile()) => 'Analisando a passada',
    };

    final big = <(String, String)>[
      switch (p) {
        RepProfile() => (
          'REP',
          targetReps == null
              ? '${s?.reps ?? 0}'
              : '${s?.reps ?? 0} de $targetReps',
        ),
        HoldProfile() => ('TEMPO', _mmss(s?.holdSeconds ?? 0)),
        GaitProfile() => (
          'PASSOS/MIN',
          (s?.cadence ?? 0) == 0 ? '—' : s!.cadence.round().toString(),
        ),
      },
      for (final m in p.metrics.where((m) => m.showLive).take(2))
        (m.label.toUpperCase(), _fmt(s?.metrics[m.key], m.unit)),
    ];

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'AO VIVO · ${status.toUpperCase()}',
            style: TextStyle(
              color: accent,
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.3,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final (label, value) in big)
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          value,
                          style: TextStyle(
                            color: text,
                            fontSize: 30,
                            fontStyle: FontStyle.italic,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: muted,
                          fontSize: 11,
                          letterSpacing: 1,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          if (_verdict(s) case final v?) ...[
            const SizedBox(height: 10),
            _Banner(
              text: v.$1,
              color: v.$2 ? good : warn,
              icon: v.$2 ? Icons.check_circle_rounded : Icons.error_rounded,
            ),
          ],
          if (footer != null) ...[const SizedBox(height: 8), footer!],
        ],
      ),
    );
  }

  /// O que mostrar agora: (texto, está certo?). A correção tem prioridade;
  /// sem correção e com o movimento em andamento, confirma que está certo.
  (String, bool)? _verdict(MotionSnapshot? s) {
    if (s == null || !s.tracking) return null;
    if (profile.view == CameraView.side && s.view == CameraView.front) {
      return (
        'Vire de lado para a câmera: de frente não dá para medir '
            'o ângulo direito.',
        false,
      );
    }
    if (s.liveCues.isNotEmpty) return (s.liveCues.first, false);
    final moving = switch (profile) {
      RepProfile() => s.phase != RepPhase.setup,
      HoldProfile() => s.inPosition,
      GaitProfile() => s.steps > 0,
    };
    return moving ? ('Movimento correto', true) : null;
  }

  static String _fmt(double? v, String unit) => v == null || v.isNaN
      ? '—'
      : '${v.round()}${unit.trim() == '°' ? '°' : ''}';

  static String _mmss(double s) {
    final t = s.floor();
    return '${(t ~/ 60).toString().padLeft(2, '0')}:'
        '${(t % 60).toString().padLeft(2, '0')}';
  }
}

class _Banner extends StatelessWidget {
  final String text;
  final Color color;
  final IconData icon;
  const _Banner({required this.text, required this.color, required this.icon});

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: const Duration(milliseconds: 150),
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        Icon(icon, color: Colors.white, size: 22),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 16,
            ),
          ),
        ),
      ],
    ),
  );
}
