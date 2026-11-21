import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_text.dart';

/// Tela travada: cobre tudo e ignora qualquer toque (no bolso, com o suor, com
/// luva). Para destravar é preciso **segurar** o botão por 1,5 segundo.
class LockOverlay extends StatefulWidget {
  final List<Widget> info; // o que continua visível (tempo, trecho, km...)
  final VoidCallback onUnlock;
  final Duration hold;
  const LockOverlay({
    required this.info,
    required this.onUnlock,
    this.hold = const Duration(milliseconds: 1500),
    super.key,
  });

  @override
  State<LockOverlay> createState() => _LockOverlayState();
}

class _LockOverlayState extends State<LockOverlay>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: widget.hold)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) {
        HapticFeedback.mediumImpact();
        widget.onUnlock();
      }
    });

  /// Soltou o dedo. Se já destravou, o overlay saiu da tela e nada a fazer.
  void _release() {
    if (mounted) _c.reset();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: ColoredBox(
        color: const Color(0xF2000000),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                const Icon(Icons.lock_rounded, color: Colors.white54, size: 28),
                const SizedBox(height: 4),
                const Text(
                  'Tela travada',
                  style: TextStyle(
                    color: Colors.white54,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                DefaultTextStyle(
                  style: AppText.display(40, color: Colors.white),
                  textAlign: TextAlign.center,
                  child: Column(children: widget.info),
                ),
                const Spacer(),
                Listener(
                  onPointerDown: (_) => _c.forward(from: 0),
                  onPointerUp: (_) => _release(),
                  onPointerCancel: (_) => _release(),
                  child: Semantics(
                    button: true,
                    label: 'Segure para destravar',
                    child: AnimatedBuilder(
                      animation: _c,
                      builder: (_, _) => SizedBox(
                        width: 96,
                        height: 96,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            SizedBox.expand(
                              child: CircularProgressIndicator(
                                value: _c.value,
                                strokeWidth: 6,
                                color: Colors.white,
                                backgroundColor: Colors.white24,
                              ),
                            ),
                            const Icon(
                              Icons.lock_open_rounded,
                              color: Colors.white,
                              size: 36,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Segure para destravar',
                  style: TextStyle(
                    color: Colors.white70,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
