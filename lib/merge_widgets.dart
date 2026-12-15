import 'ui_audio.dart';
import 'dart:math' as math;
import 'arena_canvas.dart';
import 'package:flutter/material.dart';
import 'menu_design.dart';
import 'merge.dart';
import 'premium_menu.dart' show formatCompactScore;

Color numberColor(int value) {
  const colors = [
    Color(0xFF416E8B),
    Color(0xFF267D70),
    Color(0xFF95732A),
    Color(0xFFB36330),
    Color(0xFFAD485B),
    Color(0xFF925D98),
    Color(0xFF5868B0),
    Color(0xFF387E99),
    Color(0xFF527931),
    Color(0xFFB44339),
    Color(0xFF846328),
  ];
  return colors[(value.bitLength - 2).clamp(0, 100) % colors.length];
}

class MergeStatus extends StatelessWidget {
  const MergeStatus({super.key, required this.run, this.color});
  final MergeRun run;

  /// Matches the HUD ink, which adapts to the board behind it.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final color = this.color ?? menuText;
    final danger = !run.ended && run.head <= run.upcomingGateValue;
    final style = TextStyle(
      color: color,
      fontSize: 11,
      fontWeight: FontWeight.w700,
    );
    return Semantics(
      label:
          'Snake from largest at the top to smallest at the bottom: ${run.segments.join(', ')}. '
          'Next gate requires more than ${run.upcomingGateValue}. '
          'Collect equal or smaller numbers with the solid head ball. Larger numbers are fatal.',
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('MATCH ${formatMergeNumber(run.tail)}', style: style),
            Text('  ·  ', style: style.copyWith(color: color.withAlpha(140))),
            Text(
              run.ended ? 'RUN ENDED' : 'GATE > ${run.upcomingGateValue}',
              style: style.copyWith(
                // A gate the head cannot pass yet is the one real warning.
                color: danger ? const Color(0xFFEF6958) : color,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

void paintNumberOrb(
  Canvas canvas,
  Offset center,
  int value,
  double radius, {
  bool match = false,
  bool danger = false,
  double opacity = 1,
}) {
  if (canvas is ArenaCanvas) {
    final projected = canvas;
    projected.canvas.save();
    final p = projected.point(center);
    projected.canvas.translate(p.dx, p.dy);
    paintNumberOrb(
      projected.canvas,
      Offset.zero,
      value,
      radius,
      match: match,
      danger: danger,
      opacity: opacity,
    );
    projected.canvas.restore();
    return;
  }
  if (danger) {
    canvas.drawCircle(
      center,
      radius + 4,
      Paint()
        ..color = const Color(0xFFCF4036)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
    final warning = TextPainter(
      text: const TextSpan(
        text: '!',
        style: TextStyle(
          fontFamily: 'sans-serif',
          color: Color(0xFFCF4036),
          fontSize: 12,
          fontWeight: FontWeight.w900,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    warning.paint(canvas, center + Offset(-warning.width / 2, -radius - 19));
    // Release the native paragraph now instead of waiting for GC.
    warning.dispose();
  }
  if (match)
    canvas.drawCircle(
      center,
      radius + 4,
      Paint()
        ..color = const Color(0xFFFFF4C9).withValues(alpha: opacity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  canvas.drawCircle(
    center + const Offset(0, 2),
    radius,
    Paint()..color = Colors.black.withValues(alpha: .2 * opacity),
  );
  canvas.drawCircle(
    center,
    radius,
    Paint()..color = numberColor(value).withValues(alpha: opacity),
  );
  canvas.drawCircle(
    center - Offset(radius * .28, radius * .35),
    radius * .14,
    Paint()..color = Colors.white.withValues(alpha: .27 * opacity),
  );
  final text = TextPainter(
    text: TextSpan(
      text: formatMergeNumber(value),
      style: TextStyle(
        fontFamily: 'sans-serif',
        fontSize: radius * .95,
        fontWeight: FontWeight.w900,
        color: opacity < 1 ? const Color(0xD9163D3B) : Colors.white,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  canvas.save();
  canvas.translate(center.dx, center.dy);
  final scale = math.min(1.0, radius * 1.7 / text.width);
  canvas.scale(scale);
  text.paint(canvas, Offset(-text.width / 2, -text.height / 2));
  text.dispose();
  canvas.restore();
}

class MergeResult extends StatelessWidget {
  const MergeResult({
    super.key,
    required this.run,
    required this.newBest,
    required this.onRetry,
    required this.onHome,
    this.coinsEarned = 0,
    this.coinsDoubled = false,
    this.coinDoubleOffer,
  });
  final MergeRun run;
  final int coinsEarned;
  final bool newBest, coinsDoubled;
  final Widget? coinDoubleOffer;
  final VoidCallback? onRetry, onHome;
  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: menuBackground.withAlpha(245),
      borderRadius: BorderRadius.circular(28),
    ),
    alignment: Alignment.center,
    child: SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              run.failedGate != null
                  ? 'Gate not cleared.'
                  : 'Number too large.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: menuText,
                fontSize: 24,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '${newBest ? 'NEW BEST' : 'SCORE'} ${formatCompactScore(run.score)}  ·  HIGHEST ${formatMergeNumber(run.highest)}',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: menuGold,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (coinsEarned > 0) ...[
              const SizedBox(height: 12),
              Text(
                coinsDoubled
                    ? '+${coinsEarned * 2} coins · Saved to wallet'
                    : '+$coinsEarned coins collected · Saved to wallet',
                key: const ValueKey('merge-coin-prize'),
                textAlign: TextAlign.center,
                style: TextStyle(color: menuGold, fontWeight: FontWeight.w700),
              ),
            ],
            if (coinsDoubled) ...[
              const SizedBox(height: 8),
              Text(
                'Coins doubled',
                key: const ValueKey('coins-doubled'),
                style: TextStyle(color: menuGold, fontWeight: FontWeight.w700),
              ),
            ],
            if (coinDoubleOffer != null) coinDoubleOffer!,
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: menuGold,
                  foregroundColor: menuBackground,
                ),
                onPressed: uiAction(context, onRetry),
                child: const Text('PLAY AGAIN'),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              run.notice,
              textAlign: TextAlign.center,
              style: TextStyle(color: menuMuted, fontSize: 11),
            ),
            Wrap(
              alignment: WrapAlignment.center,
              children: [
                TextButton(
                  onPressed: uiAction(context, onHome),
                  child: Text(
                    'BACK TO CLUB',
                    style: TextStyle(color: menuMuted),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
