import 'package:flutter/material.dart';

import '../analysis/form_check.dart';
import '../analysis/rep_report.dart';

/// Cartão com a avaliação de uma rep: título, nota, verificações e dica.
class RepCard extends StatelessWidget {
  final RepReport report;
  final int? totalReps;
  final Color background, text, muted, good, bad;
  final VoidCallback? onTap;

  const RepCard({
    required this.report,
    this.totalReps,
    this.background = const Color(0xEBF5F2EC),
    this.text = const Color(0xFF2B2B2B),
    this.muted = const Color(0xFF7A7A7A),
    this.good = const Color(0xFF3E8E5E),
    this.bad = const Color(0xFFC0566A),
    this.onTap,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final r = report;
    final ok = r.failed.isEmpty;
    final title = ok ? 'execução correta' : 'ajustar';
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      color: text,
                      fontSize: 24,
                      fontStyle: FontStyle.italic,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Text(
                  '${r.score}',
                  style: TextStyle(
                    color: ok ? good : bad,
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            Text(
              'REP ${r.index}${totalReps == null ? '' : ' DE $totalReps'}',
              style: TextStyle(
                color: ok ? good : bad,
                fontSize: 12,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.3,
              ),
            ),
            const SizedBox(height: 8),
            for (final c in r.results.where((c) => !c.skipped))
              _CheckLine(c, text: text, good: good, bad: bad),
            if (r.mainCue != null) ...[
              const SizedBox(height: 6),
              Text(
                r.mainCue!,
                style: TextStyle(color: bad, fontWeight: FontWeight.w700),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CheckLine extends StatelessWidget {
  final CheckResult c;
  final Color text, good, bad;
  const _CheckLine(
    this.c, {
    required this.text,
    required this.good,
    required this.bad,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      children: [
        Icon(Icons.circle, size: 9, color: c.passed ? good : bad),
        const SizedBox(width: 8),
        Expanded(
          child: Text(c.summary, style: TextStyle(color: text, fontSize: 14)),
        ),
      ],
    ),
  );
}
