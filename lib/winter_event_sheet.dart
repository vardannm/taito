import 'dart:async';
import 'package:flutter/material.dart';
import 'ball_cosmetics.dart';
import 'menu_design.dart';
import 'platforms.dart';
import 'platform_painter.dart';
import 'profile.dart';
import 'ui_audio.dart';
import 'winter_art.dart';

class WinterEventSheet extends StatefulWidget {
  const WinterEventSheet({super.key, required this.profile});
  final PlayerProfile profile;
  @override
  State<WinterEventSheet> createState() => _WinterEventSheetState();
}

class _WinterEventSheetState extends State<WinterEventSheet>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController animation = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 12),
  );
  late final Timer expiry;
  bool busy = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    expiry = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted &&
          !widget.profile.winterEventActive &&
          ModalRoute.isCurrentOf(context) == true)
        Navigator.of(context).pop(false);
    });
  }

  void synchronize() {
    if (MediaQuery.disableAnimationsOf(context) ||
        !TickerMode.valuesOf(context).enabled ||
        ModalRoute.isCurrentOf(context) == false ||
        (WidgetsBinding.instance.lifecycleState != null &&
            WidgetsBinding.instance.lifecycleState !=
                AppLifecycleState.resumed)) {
      animation.stop();
    } else if (!animation.isAnimating) {
      animation.repeat();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    synchronize();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => synchronize();
  @override
  void dispose() {
    expiry.cancel();
    WidgetsBinding.instance.removeObserver(this);
    animation.dispose();
    super.dispose();
  }

  Future<void> gift() async {
    if (busy || !widget.profile.winterEventActive) return;
    setState(() => busy = true);
    await widget.profile.claimWinterGift();
    if (mounted) setState(() => busy = false);
  }

  Widget keepsake({required bool ball}) {
    final p = widget.profile;
    final owned = ball
        ? p.ownedBalls.contains(BallCosmetic.snowGlobe)
        : p.ownedPlatforms.contains(PlatformStyle.candyCane);
    final equipped = ball
        ? p.selectedBall == BallCosmetic.snowGlobe
        : p.selectedPlatform == PlatformStyle.candyCane;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF132E32),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: winterIce.withAlpha(35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            ball ? 'A GIFT FOR YOU' : 'THE CHALLENGE REWARD',
            style: const TextStyle(
              color: winterGold,
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.5,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            ball ? 'Snow Globe' : 'Candy Cane',
            style: const TextStyle(
              color: Color(0xFFF4F3E7),
              fontSize: 22,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            ball
                ? 'A tiny evergreen, floating snow, and a glassy winter glow.'
                : 'An ivory-and-cranberry platform with polished gold tips.',
            style: TextStyle(color: menuMuted, fontSize: 12, height: 1.5),
          ),
          const SizedBox(height: 12),
          if (ball || owned)
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                key: ValueKey(ball ? 'winter-gift' : 'winter-equip-platform'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  foregroundColor: winterIce,
                  side: BorderSide(color: winterGold.withAlpha(100)),
                ),
                onPressed: uiAction(
                  context,
                  busy || equipped || !p.winterEventActive
                      ? null
                      : !owned
                      ? gift
                      : () {
                          setState(() {
                            if (ball) {
                              p.selectBall(BallCosmetic.snowGlobe);
                            } else {
                              p.selectPlatform(PlatformStyle.candyCane);
                            }
                          });
                        },
                ),
                child: Text(
                  busy
                      ? 'Unwrapping…'
                      : equipped
                      ? 'Equipped'
                      : !owned
                      ? 'Unwrap Snow Globe'
                      : 'Equip ${ball ? 'Snow Globe' : 'Candy Cane'}',
                ),
              ),
            )
          else
            Row(
              children: [
                Icon(Icons.lock_outline_rounded, color: menuMuted, size: 16),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    'Finish Starry Ascent to unlock',
                    style: TextStyle(
                      color: menuMuted,
                      fontSize: 12,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Material(
    color: const Color(0xFF0C2128),
    child: SafeArea(
      child: LayoutBuilder(
        builder: (context, bounds) {
          final wide = bounds.maxWidth >= 560;
          final paired =
              bounds.maxWidth >= 340 &&
              MediaQuery.textScalerOf(context).scale(1) <= 1.25;
          final inset = wide ? 30.0 : 22.0;
          return Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(inset, 16, inset, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'WINTER ARCADE',
                              style: TextStyle(
                                color: winterGold,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 2.5,
                              ),
                            ),
                          ),
                          IconButton(
                            key: const ValueKey('winter-close'),
                            tooltip: 'Close winter event',
                            onPressed: () => Navigator.pop(context, false),
                            icon: const Icon(
                              Icons.close_rounded,
                              color: winterIce,
                            ),
                          ),
                        ],
                      ),
                      const Text(
                        'A little winter magic.',
                        style: TextStyle(
                          color: Color(0xFFF4F3E7),
                          fontSize: 30,
                          fontWeight: FontWeight.w600,
                          height: 1.15,
                          letterSpacing: -.8,
                        ),
                      ),
                      const SizedBox(height: 7),
                      Text(
                        'Two keepsakes. One starry ascent.',
                        style: TextStyle(
                          color: menuMuted,
                          fontSize: 13,
                          letterSpacing: .2,
                        ),
                      ),
                      SizedBox(
                        height: wide
                            ? (bounds.maxHeight > 820 ? 260 : 190)
                            : 160,
                        child: CustomPaint(
                          painter: WinterHeroPainter(
                            animation: animation,
                            reducedMotion: MediaQuery.disableAnimationsOf(
                              context,
                            ),
                          ),
                        ),
                      ),
                      if (paired)
                        IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(child: keepsake(ball: true)),
                              const SizedBox(width: 12),
                              Expanded(child: keepsake(ball: false)),
                            ],
                          ),
                        )
                      else ...[
                        keepsake(ball: true),
                        const SizedBox(height: 12),
                        keepsake(ball: false),
                      ],
                    ],
                  ),
                ),
              ),
              Container(
                padding: EdgeInsets.fromLTRB(inset, 16, inset, 14),
                decoration: BoxDecoration(
                  color: const Color(0xFF10282D),
                  border: Border(
                    top: BorderSide(color: winterIce.withAlpha(25)),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'STARRY ASCENT',
                      style: TextStyle(
                        color: winterGold,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 2,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      'Light all 10 targets. Three hearts. Time the spring bars.',
                      style: TextStyle(
                        color: menuMuted,
                        fontSize: 12,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      key: const ValueKey('winter-play'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 54),
                        backgroundColor: winterGold,
                        foregroundColor: const Color(0xFF173438),
                      ),
                      onPressed: uiAction(
                        context,
                        widget.profile.winterEventActive
                            ? () => Navigator.pop(context, true)
                            : null,
                      ),
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: const Text(
                        'PLAY STARRY ASCENT',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          letterSpacing: .7,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Ends 7 Jan, 23:59 UTC · Earned gear stays yours',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: menuMuted,
                        fontSize: 10,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}

class WinterChallengeResult extends StatelessWidget {
  const WinterChallengeResult({
    super.key,
    required this.won,
    required this.profile,
    required this.onHome,
    this.onRetry,
    this.onEquip,
  });
  final bool won;
  final PlayerProfile profile;
  final VoidCallback onHome;
  final VoidCallback? onRetry, onEquip;
  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('winter-result'),
    decoration: BoxDecoration(
      color: const Color(0xF50C2128),
      borderRadius: BorderRadius.circular(28),
      border: Border.all(color: winterGold.withAlpha(80)),
    ),
    child: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'STARRY ASCENT',
              style: TextStyle(
                color: winterGold,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 2,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              won ? 'The tree is lit.' : 'A little more sparkle?',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFFF4F3E7),
                fontSize: 29,
                fontWeight: FontWeight.w600,
                letterSpacing: -.5,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              won
                  ? 'All ten lights are shining. Your winter keepsake is ready.'
                  : 'Keep clear of the holes and catch the spring bars while they are open.',
              textAlign: TextAlign.center,
              style: TextStyle(color: menuMuted, height: 1.5),
            ),
            if (won &&
                profile.ownedPlatforms.contains(PlatformStyle.candyCane)) ...[
              SizedBox(
                height: 86,
                width: 220,
                child: CustomPaint(
                  painter: PlatformPreview(PlatformStyle.candyCane),
                ),
              ),
              const Text(
                'Candy Cane platform unlocked',
                key: ValueKey('winter-reward'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: winterGold,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 14),
              OutlinedButton(
                onPressed: uiAction(context, onEquip),
                child: Text(
                  profile.selectedPlatform == PlatformStyle.candyCane
                      ? 'Equipped'
                      : 'EQUIP CANDY CANE',
                ),
              ),
            ],
            const SizedBox(height: 18),
            if (onRetry != null)
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: uiAction(context, onRetry),
                  child: Text(won ? 'PLAY AGAIN' : 'TRY AGAIN'),
                ),
              ),
            TextButton(
              onPressed: uiAction(context, onHome),
              child: const Text('BACK TO MENU'),
            ),
          ],
        ),
      ),
    ),
  );
}
