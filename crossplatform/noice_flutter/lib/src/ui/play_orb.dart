import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Large circular play/pause control used by the generator screens.
class PlayOrb extends StatelessWidget {
  const PlayOrb({
    super.key,
    required this.playing,
    required this.loading,
    required this.onPressed,
    this.accent = noiceAccent,
    this.size = 168,
  });

  final bool playing;
  final bool loading;
  final VoidCallback onPressed;
  final Color accent;
  final double size;

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      scale: playing ? 1.0 : 0.95,
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeOutCubic,
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 450),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    accent.withValues(alpha: playing ? 0.38 : 0.16),
                    accent.withValues(alpha: playing ? 0.10 : 0.04),
                  ],
                ),
                border: Border.all(
                  color: accent.withValues(alpha: playing ? 0.65 : 0.25),
                ),
                boxShadow: [
                  BoxShadow(
                    color: accent.withValues(alpha: playing ? 0.28 : 0.06),
                    blurRadius: playing ? 48 : 18,
                    spreadRadius: playing ? 6 : 0,
                  ),
                ],
              ),
            ),
            Material(
              color: Colors.transparent,
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: loading ? null : onPressed,
                child: SizedBox(
                  width: size,
                  height: size,
                  child: Center(
                    child: loading
                        ? const SizedBox(
                            width: 30,
                            height: 30,
                            child: CircularProgressIndicator(strokeWidth: 2.5),
                          )
                        : Icon(
                            playing
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            size: 62,
                            color: accent,
                          ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
