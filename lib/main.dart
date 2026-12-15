import 'ui_audio.dart';
import 'cloud_progress.dart';
import 'playtest_recorder.dart';
import 'rewarded_revive_ads.dart';
import 'ad_consent.dart';
import 'app_analytics.dart';
import 'privacy_policy.dart';
import 'infinite_music.dart';
import 'level_music.dart';
export 'pivot_board.dart';
import 'pivot_board.dart';
import 'club.dart';
import 'coin_store.dart' show WalletButton;
import 'control_options.dart';
import 'settings_sheet.dart';
import 'run_coin_summary.dart';
import 'infinite_painter.dart';
import 'ball_shop.dart';
import 'ball_world.dart';
import 'daily_prize_sheet.dart';
import 'achievement_sheet.dart';
import 'infinite_progress.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show
        LicenseEntryWithLineBreaks,
        LicenseRegistry,
        kReleaseMode,
        kIsWeb,
        defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'board_painter.dart';
import 'game.dart';
import 'menu_design.dart';
import 'premium_menu.dart';
import 'shop_design.dart';
import 'enemy_sounds.dart';
import 'levels.dart';
import 'level_picker.dart';
import 'profile.dart';
import 'onboarding.dart';
import 'tutorial_spotlight.dart';
import 'two_finger_feedback.dart';
import 'rewards.dart';
import 'mastery_widgets.dart';
import 'level_fireworks.dart';
import 'analog_controls.dart';
import 'tilt_lift_controls.dart';
import 'merge_widgets.dart';
import 'merge.dart';
import 'menu_mode_backdrops.dart';
import 'mode_carousel.dart';
import 'mode_world_preview.dart';
import 'heart_loss_effect.dart';
import 'control_hint.dart';
import 'control_glass.dart';
import 'one_finger_controls.dart';
import 'boot_splash.dart';
import 'responsive_layout.dart';
import 'infinite_coin_chip.dart';
import 'infinite_boss.dart';
import 'device_orientation.dart';
import 'winter_art.dart';
import 'winter_event_sheet.dart';
import 'ball_cosmetics.dart';
import 'platforms.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'Montserrat',
    ], await rootBundle.loadString('assets/fonts/Montserrat-OFL.txt'));
  });
  final isIOSPhone = await initializeDeviceOrientation();
  // Full screen: hides the status bar (time, battery) and Android's nav bar;
  // a swipe from the edge shows them briefly. SafeAreas still avoid the notch.
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  SystemChrome.setSystemUIOverlayStyle(
    SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: menuBackground,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  // Explicit local device testing uses the isolated test economy. Release
  // builds always boot the normal saved wallet, even if the define is present.
  const deviceTestCoins =
      !kReleaseMode && bool.fromEnvironment('GILT_DEVICE_TEST_COINS');
  final profile = PlayerProfile(unlimitedCoins: deviceTestCoins);
  await profile.load();
  final cloudProgress = !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS
      ? CloudProgress(profile)
      : null;
  final analytics = await AppAnalytics.initialize();
  final adConsent = AdConsent();
  // Without a saved choice, analytics follows the consent region once known.
  adConsent.addListener(
    () => unawaited(analytics.applyRegionalDefault(adConsent.regulated)),
  );
  runApp(
    ArcadeApp(
      isIOSPhone: isIOSPhone,
      profile: profile,
      cloudProgress: cloudProgress,
      analytics: analytics,
      reviveAds: GoogleRewardedReviveAds(
        canRequestAds: adConsent.canRequestAds,
      ),
      adConsent: adConsent,
      intro: true,
    ),
  );
}

class ArcadeApp extends StatelessWidget {
  const ArcadeApp({
    super.key,
    required this.profile,
    this.analytics,
    this.reviveAds,
    this.adConsent,
    this.intro = false,
    this.isIOSPhone = false,
    this.cloudProgress,
  });
  final PlayerProfile profile;
  final CloudProgress? cloudProgress;
  final AppAnalytics? analytics;
  final RewardedReviveAds? reviveAds;
  final AdConsent? adConsent;
  final bool isIOSPhone;

  /// The boot animation belongs to the real launch only; tests pump this app
  /// straight into the menu rather than waiting an intro out.
  final bool intro;
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'Rollrise: Ball Balance',
    theme: arcadeMenuTheme(),
    // Wrapping the navigator keeps the intro above anything the menu opens.
    builder: (context, child) => UiAudioScope(
      enabled: () => profile.effectiveSoundVolume > 0,
      volume: () => profile.effectiveSoundVolume,
      child: PhoneOrientationFrame(
        isIOSPhone: isIOSPhone,
        child: TooltipVisibility(
          visible: false,
          child: intro
              ? GiltIntroGate(
                  ball: profile.selectedBall,
                  platform: profile.selectedPlatform,
                  child: child ?? const SizedBox(),
                )
              : child ?? const SizedBox(),
        ),
      ),
    ),
    home: GameScreen(
      profile: profile,
      cloudProgress: cloudProgress,
      analytics: analytics,
      reviveAds: reviveAds,
      adConsent: adConsent,
    ),
  );
}

class GameScreen extends StatefulWidget {
  const GameScreen({
    super.key,
    required this.profile,
    this.analytics,
    this.reviveAds,
    this.adConsent,
    this.cloudProgress,
  });
  final PlayerProfile profile;
  final AppAnalytics? analytics;
  final RewardedReviveAds? reviveAds;
  final AdConsent? adConsent;
  final CloudProgress? cloudProgress;
  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  final game = BalanceGame();
  final frame = ValueNotifier<int>(0);
  final hud = ValueNotifier<Object?>(null);
  final backdrop = ValueNotifier<int>(0);
  final feedback = GameFeedback();
  final enemySounds = EnemySoundDirector();
  final playtest = PlaytestRecorder();
  late final analytics = widget.analytics ?? AppAnalytics();
  late final reviveAds = widget.reviveAds ?? const UnavailableReviveAds();
  bool reviveDeclined = false, adBusy = false;
  String? reviveError;
  String? coinDoubleError;
  bool get offeringRevive =>
      (game.canReviveInfinite || game.canReviveMerge) &&
      reviveAds.supported &&
      !reviveDeclined;
  bool get offeringCoinDouble =>
      reviveAds.supported &&
      (profile.canDoubleInfiniteCoins(game) ||
          profile.canDoubleMergeCoins(game) ||
          profile.canDoubleLevelCoins(game));
  final touch = [0.0, 0.0];
  final keyboard = [0.0, 0.0];
  late final Ticker ticker;
  Duration? previous;
  double accumulator = 0;
  Timer? winterTimer;
  bool _lastWinterActive = false;
  bool get showWinterEntry => profile.winterEventActive && !tutorialActive;
  Timer? resumeTimer;
  int resumeSeconds = 0;
  UiAudio? _resumeAudio;
  bool recorded = false, newBest = false, briefing = false;
  TutorialRun? tutorialRun;
  bool tutorialSheetOpen = false;
  final shopOriginKey = GlobalKey();
  final achievementsOriginKey = GlobalKey();
  final dailyPrizesOriginKey = GlobalKey();
  final tutorialLevelsKey = GlobalKey();
  final tutorialDailyKey = GlobalKey();
  final tutorialPlayKey = GlobalKey();
  final tutorialHeartsKey = GlobalKey();
  final tutorialScoreKey = GlobalKey();
  final tutorialCoinsKey = GlobalKey();
  bool get tutorialActive => !profile.tutorialSeen && profile.tutorial.active;
  TutorialStep get tutorialStep => profile.tutorial.step;

  /// Lessons play on the opened board. Between them the tutorial guides the
  /// ordinary menu, where only Play opens the board.
  bool get tutorialBoard => tutorialActive && !entrance.isDismissed;

  /// The Levels lessons point at All levels, which only Classic shows.
  bool get tutorialOnLevels =>
      tutorialActive &&
      const [
        TutorialStep.levels,
        TutorialStep.level1,
        TutorialStep.classicPlay,
      ].contains(tutorialStep);

  /// The world the menu opens on: the tutorial's lesson world, otherwise the
  /// mode last played, which the Continue card offers.
  int get menuWorld {
    if (tutorialOnLevels) return 1;
    if (tutorialActive) return 0;
    return math.max(0, arcadeModes.indexOf(profile.lastPlayedMode));
  }

  /// Only the menu's own worlds become the Continue card; Daily stays a tile.
  void rememberPlayedMode(GameMode mode) {
    if (arcadeModes.contains(mode)) profile.lastPlayedMode = mode;
  }

  TutorialStep? loggedTutorialStep;

  void tutorialChanged() {
    final step = profile.tutorial.step;
    if (step != loggedTutorialStep) {
      loggedTutorialStep = step;
      analytics.record('tutorial_progress', {'step': step.name});
    }
    unawaited(profile.saveTutorial());
    if (mounted) setState(() {});
  }

  void advanceTutorial(TutorialStep step) {
    profile.tutorial.step = step;
    tutorialChanged();
  }

  void skipTutorial() {
    // The tutorial opens its boards full-screen before the first move. Once
    // it ends, nothing can start that board, so hand back to the menu.
    final unstarted = game.waitingForInput && !entrance.isDismissed;
    // The last lesson ends here too, so the step tells skip from finish.
    analytics.record('tutorial_complete', {'at_step': tutorialStep.name});
    loggedTutorialStep = TutorialStep.completed;
    unawaited(profile.completeTutorial());
    game.endTutorialCourse();
    tutorialRun = null;
    if (game.waitingForInput && !unstarted) syncControlMode();
    setState(() {});
    if (unstarted) unawaited(home());
  }

  void replayTutorial() {
    unawaited(profile.replayTutorial());
    setState(() {
      // Open the board first, so the lesson board accepts the first touch.
      entrance.value = 1;
      prepareInfinite();
    });
  }

  bool readyRetry = false;

  final carouselKey = GlobalKey<ModeCarouselState>();

  /// Actors and text for the per-mode menu backgrounds, kept across frames.
  final menuScene = MenuBackdropScene();
  final boardKey = GlobalKey();
  final analogKey = GlobalKey();
  late final AnimationController entrance;
  bool returning = false;
  final heartEffects = <HeartLossEffect>[];
  final effectsKey = GlobalKey();
  int observedLives = 3;
  double get expansion =>
      Curves.easeInOutCubic.transform((entrance.value / .78).clamp(0.0, 1.0));
  double get chromeOpacity => entrance.isCompleted
      ? 0
      : 1 - ((entrance.value - .78) / .22).clamp(0.0, 1.0);
  double bottomControlHeight(BuildContext context) => game.bottomControls
      ? (MediaQuery.sizeOf(context).height * .19).clamp(104.0, 140.0)
      : 0;

  BoardViewport boardViewport(Size size) =>
      (boardKey.currentWidget as PivotBoard?)?.viewportFor(
        size,
        MediaQuery.sizeOf(context),
      ) ??
      BoardViewport.forGame(size, game, fillWidth: expansion);
  int selectedMode = 0;
  PlayerProfile get profile => widget.profile;

  Future<void> refreshDailyPrizeDate() async {
    await profile.refreshRewardTime();
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _lastWinterActive = profile.winterEventActive;
    winterTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      final active = profile.winterEventActive;
      if (mounted && active != _lastWinterActive)
        setState(() => _lastWinterActive = active);
    });
    unawaited(refreshDailyPrizeDate());
    profile.onAnalyticsEvent = analytics.record;
    loggedTutorialStep = profile.tutorial.step;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(widget.adConsent?.initialize());
      if (mounted) widget.cloudProgress?.start();
    });
    entrance =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 560),
        )..addListener(() {
          if (mounted) setState(() {});
        });
    ticker = createTicker(tick);
    if (profile.tutorialSeen) profile.tutorial.step = TutorialStep.completed;
    if (tutorialActive && tutorialStep == TutorialStep.shopBrowse) {
      profile.tutorial.step = TutorialStep.levels;
      unawaited(profile.saveTutorial());
    }
    if (tutorialActive &&
        (tutorialStep.inInfinite || tutorialStep == TutorialStep.classicPlay))
      entrance.value = 1;
    prepareWorld(menuWorld);
    game.onInputStarted = () {
      tutorialRun?.configure();
      analytics.startRun(game);
      if (game.mode == GameMode.classic && !game.winterChallenge)
        profile.classicLevel = game.level;
      if (!game.winterChallenge) rememberPlayedMode(game.mode);
      unawaited(profile.save());
      playtest.record("run_started", {
        "mode": game.mode.name,
        "control": game.controlMode.name,
        "retry": readyRetry,
      });
      // Do not reset controls or replace the board on the starting touch.
      enterWorld();
      setState(() {});
    };
    WidgetsBinding.instance.addObserver(this);
    HardwareKeyboard.instance.addHandler(onKey);
    final cloud = widget.cloudProgress;
    if (cloud != null) {
      cloud.canRestore = () =>
          mounted && game.waitingForInput && !returning && !adBusy;
      cloud.onWillRestore = () {
        clearControls();
        game.inputLocked = true;
      };
      cloud.onRestored = () {
        if (!mounted) return;
        setState(() {
          entrance.value =
              tutorialActive &&
                  (tutorialStep.inInfinite ||
                      tutorialStep == TutorialStep.classicPlay)
              ? 1
              : 0;
          prepareWorld(menuWorld);
        });
        syncMusic();
      };
    }
    if (tutorialActive &&
        [
          TutorialStep.shopBall,
          TutorialStep.shopPlatform,
          TutorialStep.level1,
        ].contains(tutorialStep)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (tutorialStep == TutorialStep.level1) {
          unawaited(selectLevel());
        } else {
          unawaited(showBallShop());
        }
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    profile.applyControlLayout(
      shortestSide: MediaQuery.sizeOf(context).shortestSide,
    );
    if (profile.applyInitialControlDefault(
      shortestSide: MediaQuery.sizeOf(context).shortestSide,
    )) {
      unawaited(profile.save());
    }
    syncControlMode();
  }

  void syncControlMode() {
    final control = controlForMode(game.mode);
    if (game.controlMode != control) {
      clearControls();
      game.setControlMode(control);
    }
  }

  void runTicker() {
    previous = null;
    accumulator = 0;
    if (!ticker.isActive) ticker.start();
  }

  void enterWorld() {
    if (MediaQuery.disableAnimationsOf(context)) {
      entrance.value = 1;
    } else {
      entrance.forward();
    }
    if (!game.paused) runTicker();
  }

  void spawnHeartLoss() {
    final board = boardKey.currentContext?.findRenderObject() as RenderBox?;
    final layer = effectsKey.currentContext?.findRenderObject() as RenderBox?;
    if (board == null || layer == null || !board.hasSize || !layer.hasSize)
      return;
    final viewport = boardViewport(board.size);
    final point = viewport.project(
      Offset(game.ballX, game.screenY(game.platformY(game.ballX))),
    );
    final origin =
        layer.globalToLocal(board.localToGlobal(point)) - const Offset(0, 20);
    if (heartEffects.length == 3) heartEffects.removeAt(0);
    heartEffects.add(HeartLossEffect(origin));
  }

  void tick(Duration now) {
    final delta = previous == null
        ? 1 / 120
        : (now - previous!).inMicroseconds / 1000000;
    previous = now;
    for (final effect in heartEffects) {
      effect.age += delta;
    }
    heartEffects.removeWhere((effect) => effect.finished);
    accumulator += math.min(delta, .05);
    final inputEpoch = game.inputEpoch;
    final before =
        '${game.phase}/${game.target}/${game.lives}/${game.inputEpoch}/$recorded/${game.boss?.phase}';
    final enemyCues = <EnemyCue>{};
    while (accumulator >= 1 / 120) {
      game.step(1 / 120);
      enemyCues.addAll(enemySounds.capture(game));
      tutorialRun?.tick(1 / 120);
      accumulator -= 1 / 120;
    }
    if (game.lives < observedLives) spawnHeartLoss();
    syncMusic();
    for (final cue in enemyCues) {
      unawaited(feedback.playEnemy(cue));
    }
    observedLives = game.lives;
    // Feedback (including a lost heart) must not invalidate held input.
    // Only simulation transitions that actually clear input release keys.
    if (game.inputEpoch != inputEpoch) {
      touch.fillRange(0, 2, 0);
      keyboard.fillRange(0, 2, 0);
    }
    profile.bankLevelStar(game);
    profile.bankCoins(game);
    if (game.event != null) {
      playtest.record(game.event!.name, {
        "mode": game.mode.name,
        "target": game.completed,
        "misses": game.misses,
      });
      unawaited(
        feedback.play(
          game.event!,
          profile,
          mode: game.mode,
          stars: game.event == GameEvent.complete ? levelResultStars : null,
        ),
      );

      game.event = null;
    }
    analytics.observeBoss(game);
    if (game.finished && offeringRevive) analytics.offerAd('revive', game);
    if (!offeringRevive) recordFinalResult();
    // Rebuild HUD text only when its displayed values change, not every frame.
    hud.value = (
      game.score,
      game.metres,
      game.lives,
      game.target,
      game.elapsed.ceil(),
      game.hazardLabel,
      game.dangerActive,
      game.section,
      game.survival.combo,
      game.paceLevel,
      game.survival.noticeTime > 0 ? game.survival.notice : '',
      game.survival.shield.ceil(),
      game.survival.recovery.ceil(),
      game.coinsCollected,
      // Redraw the coin chip through its short pickup animation only.
      game.lastCoinAge < InfiniteCoinChip.popSeconds
          ? (game.lastCoinAge * 60).floor()
          : -1,
      game.coins.length,
      game.levelStarCollected,
      game.merging ? game.mergeRun.highest : 0,
    );
    backdrop.value = (game.survival.visualCombo * 64).round();
    frame.value++;
    if (game.finished && heartEffects.isEmpty) ticker.stop();
    if (before !=
        '${game.phase}/${game.target}/${game.lives}/${game.inputEpoch}/$recorded/${game.boss?.phase}')
      setState(() {});
  }

  void recordFinalResult() {
    if (game.finished && !recorded) {
      recorded = true;
      analytics.finishRun(game);
      playtest.record("run_finished", {
        "mode": game.mode.name,
        "won": game.won,
        "score": game.score,
        "activeSeconds": game.elapsed,
      });
      if (tutorialActive &&
          tutorialStep == TutorialStep.classicPlay &&
          game.mode == GameMode.classic &&
          !game.winterChallenge &&
          game.level == 1) {
        advanceTutorial(TutorialStep.dailyChallenge);
      }
      if (!game.practice) {
        newBest = profile.recordResult(game);
        unawaited(profile.save());
      }
      if (offeringCoinDouble) analytics.offerAd('double_coins', game);
    }
  }

  void declineRevive() {
    if (adBusy) return;
    setState(() {
      reviveDeclined = true;
      reviveError = null;
      recordFinalResult();
    });
  }

  Future<void> watchReviveAd() async {
    if (!offeringRevive || adBusy) return;
    final serial = game.runSerial;
    setState(() {
      adBusy = true;
      reviveError = null;
    });
    ticker.stop();
    clearControls();
    syncMusic();
    ReviveAdResult result;
    try {
      result = await reviveAds.show();
    } catch (_) {
      result = ReviveAdResult.unavailable;
    }
    analytics.adResult('revive', result.name);
    if (!mounted) return;
    if (game.runSerial != serial) {
      setState(() => adBusy = false);
      return;
    }
    setState(() {
      adBusy = false;
      if (result == ReviveAdResult.earned &&
          (game.merging ? game.reviveMerge() : game.reviveInfinite())) {
        reviveDeclined = true;
        observedLives = game.lives;
        heartEffects.clear();
        final lifecycle = WidgetsBinding.instance.lifecycleState;
        if (lifecycle != null && lifecycle != AppLifecycleState.resumed) {
          game.setPaused(true);
        } else {
          runTicker();
        }
        frame.value++;
      } else {
        reviveError = result == ReviveAdResult.dismissed
            ? (game.merging
                  ? 'Finish watching the ad to continue your snake.'
                  : 'Finish watching the ad to earn your extra heart.')
            : 'No ad available right now. Try again or end the run.';
      }
    });
    syncMusic();
  }

  Future<void> watchCoinDoubleAd() async {
    if (!offeringCoinDouble || adBusy) return;
    final rewardedGame = game;
    final serial = game.runSerial;
    setState(() {
      adBusy = true;
      coinDoubleError = null;
      reviveDeclined = true;
      reviveError = null;
      recordFinalResult();
    });
    ticker.stop();
    clearControls();
    syncMusic();
    ReviveAdResult result;
    try {
      result = await reviveAds.show();
    } catch (_) {
      result = ReviveAdResult.unavailable;
    }
    analytics.adResult('double_coins', result.name);
    if (!mounted) return;
    if (!identical(game, rewardedGame) || game.runSerial != serial) {
      setState(() => adBusy = false);
      return;
    }
    setState(() {
      adBusy = false;
      if (result == ReviveAdResult.earned) {
        profile.doubleRunCoins(game);
      } else {
        coinDoubleError = result == ReviveAdResult.dismissed
            ? 'Finish watching the ad to double your coins.'
            : 'No ad available right now. Try again or keep your coins.';
      }
    });
    syncMusic();
  }

  void clearControls() {
    touch.fillRange(0, 2, 0);
    keyboard.fillRange(0, 2, 0);
    game.clearInput();
  }

  void input(int side, double value) {
    touch[side] = value;
    applyInput();
  }

  void applyInput() {
    if (!game.canControl) return;
    game.leftInput = (touch[0] + keyboard[0]).clamp(-1.0, 1.0);
    game.rightInput = (touch[1] + keyboard[1]).clamp(-1.0, 1.0);
  }

  bool onKey(KeyEvent event) {
    if ((!tutorialBoard && !playArmed && game.waitingForInput) ||
        returning ||
        ModalRoute.of(context)?.isCurrent != true)
      return false;
    final key = event.logicalKey;
    const controlKeys = [
      LogicalKeyboardKey.keyW,
      LogicalKeyboardKey.keyS,
      LogicalKeyboardKey.arrowUp,
      LogicalKeyboardKey.arrowDown,
    ];
    if (key == LogicalKeyboardKey.escape &&
        event is KeyDownEvent &&
        game.started &&
        !game.waitingForInput &&
        !game.finished) {
      pause();
      return true;
    }
    if (!controlKeys.contains(key)) return false;
    if (event is KeyDownEvent) game.beginInput();
    final held = HardwareKeyboard.instance.logicalKeysPressed;
    keyboard[0] =
        (held.contains(LogicalKeyboardKey.keyS) ? 1.0 : 0) -
        (held.contains(LogicalKeyboardKey.keyW) ? 1.0 : 0);
    keyboard[1] =
        (held.contains(LogicalKeyboardKey.arrowDown) ? 1.0 : 0) -
        (held.contains(LogicalKeyboardKey.arrowUp) ? 1.0 : 0);
    applyInput();
    return true;
  }

  ControlMode? get tutorialControl =>
      tutorialActive && profile.tutorial.twoFingerReplay
      ? ControlMode.twoFinger
      : null;

  ControlMode controlForMode(GameMode mode) =>
      tutorialControl ?? profile.controlMode;

  void start(
    GameMode mode, {
    DateTime? challengeDate,
    bool winterChallenge = false,
  }) => setState(() {
    if (winterChallenge && !profile.winterEventActive) return;
    if (adBusy) return;
    // Practice remains an internal lesson simulation, never a player mode.
    if (mode == GameMode.practice) return;
    if (!winterChallenge) rememberPlayedMode(mode);
    if (game.finished) recordFinalResult();
    reviveDeclined = false;
    reviveError = null;
    coinDoubleError = null;
    if (mode == GameMode.infinite) {
      prepareInfinite(retry: game.infinite && game.finished);
      entrance.reverse();
      return;
    }
    if (mode == GameMode.classic &&
        !winterChallenge &&
        !profile.isClassicLevelUnlocked(profile.classicLevel)) {
      unawaited(selectLevel());
      return;
    }
    final index = arcadeModes.indexOf(mode);
    if (index >= 0 && !winterChallenge) {
      carouselKey.currentState?.jumpTo(index);
      selectedMode = index;
    }
    playtest.record("run_started", {
      "mode": mode.name,
      "control": controlForMode(mode).name,
      "level": profile.classicLevel,
      "retry":
          game.finished &&
          game.mode == mode &&
          (mode != GameMode.classic || profile.classicLevel == game.level) &&
          (mode != GameMode.daily ||
              DailyChallenge.key(challengeDate ?? DateTime.now()) ==
                  game.dailyKey),
    });
    clearControls();
    recorded = newBest = false;
    game.setControlMode(controlForMode(mode));
    game.cabinet = profile.cabinet;
    profile.applySurvivalUpgrades(game);
    game.cosmetic = profile.selectedBall;
    game.platformStyle = profile.selectedPlatform;
    game.cabinet = profile.cabinet;
    game.haloJoystick = profile.haloJoystick;
    game.levelStarAlreadyOwned = profile.hasCollectedLevelStar(
      profile.classicLevel,
    );
    profile.applyInfiniteStart(game, tutorial: tutorialActive);
    game.start(
      gameMode: mode,
      levelNumber: profile.classicLevel,
      challengeDate: winterChallenge ? profile.winterNow : challengeDate,
      winterChallenge: winterChallenge,
      waitForInput:
          tutorialActive &&
          tutorialStep == TutorialStep.classicPlay &&
          mode == GameMode.classic,
    );
    if (winterChallenge) {
      game.cosmetic = BallCosmetic.snowGlobe;
      game.platformStyle = PlatformStyle.candyCane;
    }
    tutorialRun = null;
    briefing = game.finale;
    analytics.selectMode(game.mode);
    analytics.startRun(game);
    if (briefing) game.setPaused(true);
    observedLives = game.lives;
    heartEffects.clear();
    enterWorld();
    syncMusic();
  });
  Future<void> selectLevel() => trackScreen('levels', _selectLevel);

  Future<void> _selectLevel() async {
    setState(() => tutorialSheetOpen = true);
    if (tutorialActive && tutorialStep == TutorialStep.levels)
      advanceTutorial(TutorialStep.level1);
    final originBox =
        tutorialLevelsKey.currentContext?.findRenderObject() as RenderBox?;
    final viewport = MediaQuery.sizeOf(context);
    final origin = originBox != null && originBox.hasSize
        ? originBox.localToGlobal(Offset.zero) & originBox.size
        : Rect.fromCenter(
            center: Offset(viewport.width / 2, viewport.height - 48),
            width: 48,
            height: 48,
          );
    await Navigator.of(context).push<void>(
      ShopRevealRoute(
        name: '/levels',
        origin: origin,
        reducedMotion: MediaQuery.disableAnimationsOf(context),
        builder: (context) => SafeArea(
          child: LevelPicker(
            tutorial:
                tutorialActive &&
                [
                  TutorialStep.level1,
                  TutorialStep.classicPlay,
                ].contains(tutorialStep),
            onSkipTutorial: skipTutorial,
            selected: profile.classicLevel,
            totalStars: profile.totalStars,
            allLevelsUnlocked: profile.temporaryLevelAccess,
            controlMode: tutorialControl ?? profile.preferredControlMode,
            haloJoystick: profile.haloJoystick,
            remainingPrize: profile.remainingLevelPrize,
            recordForControl: (number, mode) =>
                profile.levelRecord(number, mode),
            records: {
              for (var i = 1; i <= ClassicLevels.count; i++)
                i: profile.levelRecord(i, controlForMode(GameMode.classic)),
            },
            controlLabel: controlForMode(GameMode.classic).label,
            onSelected: (number) {
              if (!profile.selectClassicLevel(number)) return;
              if (tutorialActive &&
                  [
                    TutorialStep.level1,
                    TutorialStep.classicPlay,
                  ].contains(tutorialStep) &&
                  number == 1) {
                advanceTutorial(TutorialStep.classicPlay);
              }
              unawaited(profile.save());
              Navigator.pop(context);
              start(GameMode.classic);
            },
          ),
        ),
      ),
    );
    if (mounted) setState(() => tutorialSheetOpen = false);
  }

  Future<void> showMerge() => trackScreen('merge_info', _showMergeSheet);

  Future<void> _showMergeSheet() => showModalBottomSheet<void>(
    context: context,
    backgroundColor: menuBackground,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .7,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'NUMBER MERGE',
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Steer the solid head ball into numbers. Smaller balls trail below it from largest to smallest, following your turns like a snake. Matching values combine anywhere in the snake and can cascade into one bigger ball.',
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Collect equal or smaller numbers with the head ball. Touching a larger number ends the run: dodge the red rings! The first gate arrives at ${MergeRun.gateInterval} score. After clearing it, earn at least ${MergeRun.gateInterval} fresh points for the next; this gap grows with your main ball. Gates scale with your ball and at least double each time. Your main ball must be strictly greater than its number to pass. Matching values merge anywhere in the snake. Keep merging to reach higher numbers. Collect gold coins with the head ball: each is worth 1–10 coins as your ball grows, and collected coins are saved even when you lose.',
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'BEST ${formatCompactScore(profile.mergeBest)}  ·  HIGHEST ${formatMergeNumber(profile.mergeHighest)}',
                        style: label(menuGold),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: uiAction(context, () {
                    Navigator.pop(context);
                    start(GameMode.merge2048);
                  }),
                  child: const Text('PLAY MERGE'),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Future<void> showWinterEvent() =>
      trackScreen('winter_arcade', _showWinterEvent);

  Future<void> _showWinterEvent() async {
    if (!showWinterEntry || adBusy || !game.waitingForInput) return;
    final window = MediaQuery.sizeOf(context);
    final play = window.width >= 600
        ? await showDialog<bool>(
            context: context,
            builder: (context) => Dialog(
              backgroundColor: const Color(0xFF0C2128),
              insetPadding: const EdgeInsets.all(24),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(28),
                child: SizedBox(
                  width: 640,
                  height: math.min(900, window.height - 48),
                  child: WinterEventSheet(profile: profile),
                ),
              ),
            ),
          )
        : await showModalBottomSheet<bool>(
            context: context,
            isScrollControlled: true,
            backgroundColor: const Color(0xFF0C2128),
            builder: (context) => ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(28),
              ),
              child: SizedBox(
                height: window.height * .94,
                child: WinterEventSheet(profile: profile),
              ),
            ),
          );
    if (!mounted) return;
    if (play == true && profile.winterEventActive) {
      start(GameMode.classic, winterChallenge: true);
    } else {
      setState(() => prepareWorld(selectedMode));
    }
  }

  Future<void> showDaily() {
    final date = DailyChallenge.day(DateTime.now());
    final viewport = MediaQuery.sizeOf(context);
    return openPage(
      '/daily_challenge',
      pageOrigin(tutorialDailyKey, Offset(48, viewport.height - 48)),
      (_) => DailyCard(
        date: date,
        profile: profile,
        onPlay: () {
          Navigator.pop(context);
          start(GameMode.daily, challengeDate: date);
        },
      ),
    );
  }

  /// Where a full-screen menu page grows from: [key]'s button, or a small
  /// square at [fallback] when that button is not on screen.
  Rect pageOrigin(GlobalKey key, Offset fallback) {
    final box = key.currentContext?.findRenderObject() as RenderBox?;
    return box != null && box.hasSize
        ? MatrixUtils.transformRect(
            box.getTransformTo(null),
            Offset.zero & box.size,
          )
        : Rect.fromCenter(center: fallback, width: 48, height: 48);
  }

  /// Opens a menu page like the shop: it grows from [origin], keeps a back
  /// button on top and closes with a right swipe.
  Future<void> openPage(String name, Rect origin, WidgetBuilder builder) =>
      trackScreen(
        name.replaceAll('/', ''),
        () => Navigator.of(context).push<void>(
          ShopRevealRoute(
            name: name,
            origin: origin,
            reducedMotion: MediaQuery.disableAnimationsOf(context),
            builder: (context) => SwipeBackPage(child: builder(context)),
          ),
        ),
      );

  /// Logs [name] as the current screen while [open] is showing.
  Future<T> trackScreen<T>(String name, Future<T> Function() open) async {
    analytics.screen(name);
    try {
      return await open();
    } finally {
      analytics.returnToMenu();
    }
  }

  Future<void> showAchievements() async {
    final viewport = MediaQuery.sizeOf(context);
    await openPage(
      '/achievements',
      pageOrigin(
        achievementsOriginKey,
        Offset(viewport.width - 48, viewport.height - 48),
      ),
      (_) => AchievementSheet(profile: profile),
    );
    if (mounted) setState(() {});
  }

  Future<void> showDailyPrizes() async {
    final viewport = MediaQuery.sizeOf(context);
    await openPage(
      '/daily_prizes',
      pageOrigin(dailyPrizesOriginKey, Offset(viewport.width - 80, 48)),
      (_) => DailyPrizeSheet(profile: profile),
    );
    if (mounted) setState(() {});
  }

  Future<void> showBallShop() async {
    setState(() => tutorialSheetOpen = true);
    if (tutorialActive && tutorialStep == TutorialStep.shop)
      advanceTutorial(TutorialStep.shopBall);
    analytics.openShop(game.mode);
    final originBox =
        shopOriginKey.currentContext?.findRenderObject() as RenderBox?;
    final viewport = MediaQuery.sizeOf(context);
    final origin = originBox != null && originBox.hasSize
        ? originBox.localToGlobal(Offset.zero) & originBox.size
        : Rect.fromCenter(
            center: Offset(48, viewport.height - 48),
            width: 48,
            height: 48,
          );
    await Navigator.of(context).push<void>(
      ShopRevealRoute(
        origin: origin,
        reducedMotion: MediaQuery.disableAnimationsOf(context),
        builder: (_) => BallShop(
          shopAd: reviveAds.supported
              ? () async {
                  final result = await reviveAds.show();
                  analytics.adResult('shop_coins', result.name);
                  if (result == ReviveAdResult.earned)
                    await profile.creditShopAd();
                  return result;
                }
              : null,
          profile: profile,
          onTutorialChanged: tutorialChanged,
          onSkipTutorial: skipTutorial,
        ),
      ),
    );
    analytics.returnToMenu();
    if (mounted)
      setState(() {
        tutorialSheetOpen = false;
        if (tutorialActive && tutorialStep == TutorialStep.shopBrowse)
          advanceTutorial(TutorialStep.levels);
        profile.applySurvivalUpgrades(game);
        game.cosmetic = profile.selectedBall;
        game.platformStyle = profile.selectedPlatform;
        game.cabinet = profile.cabinet;
        if (game.waitingForInput) {
          prepareWorld(tutorialOnLevels ? 1 : selectedMode);
        }
      });
  }

  /// Classic/Daily use level loops; Infinite blends adaptive arrangements. Pausing
  /// holds the track rather than restarting it.
  void syncMusic() {
    unawaited(feedback.setSoundVolume(profile.effectiveSoundVolume));
    feedback.setEnemyEffectsEnabled(
      profile.effectiveSoundVolume > 0 &&
          game.started &&
          game.phase == GamePhase.playing &&
          !game.paused &&
          !game.waitingForInput &&
          !returning,
    );
    final track = game.infinite
        ? InfiniteMusic.asset
        : LevelMusic.trackFor(game.mode, game.level);
    final wants =
        profile.effectiveMusicVolume > 0 && game.started && !game.finished;
    unawaited(
      feedback.updateMusic(
        track: wants ? track : null,
        volume: (game.infinite ? .32 : .23) * profile.effectiveMusicVolume,
        playing: !game.paused && !game.waitingForInput && !returning,
        playbackSession: game.runSerial,
        mix: InfiniteMusic.mixFor(
          seconds: game.elapsed,
          pace: game.pace,
          boss: game.boss != null || game.bossWarningSeconds != null,
        ),
      ),
    );
  }

  bool get _usesResumeCountdown => game.infinite || game.merging;

  void pause() => setState(() {
    briefing = false;
    clearControls();
    if (resumeSeconds > 0) {
      cancelResumeCountdown();
      return;
    }
    if (game.paused && _usesResumeCountdown) {
      resumeSeconds = 3;
      _resumeAudio = UiAudio.of(context);
      unawaited(_resumeAudio?.play(UiCue.countdown));
      resumeTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        setState(() {
          resumeSeconds--;
          if (resumeSeconds == 0) {
            cancelResumeCountdown();
            clearControls();
            game.setPaused(false);
            syncMusic();
            runTicker();
          } else {
            unawaited(_resumeAudio?.play(UiCue.countdown));
          }
        });
      });
      return;
    }
    game.setPaused(!game.paused);
    syncMusic();
    if (game.paused) {
      ticker.stop();
    } else {
      runTicker();
    }
  });

  void cancelResumeCountdown() {
    resumeTimer?.cancel();
    resumeTimer = null;
    resumeSeconds = 0;
    _resumeAudio?.silence();
    _resumeAudio = null;
  }

  void prepareInfinite({bool retry = false}) {
    prepareWorld(0, retry: retry);
  }

  /// Stars a classic level win shows, counting a bonus star collected on an
  /// earlier run just as the result screen does. Null outside classic levels.
  int? get levelResultStars => game.mode == GameMode.classic && game.won
      ? LevelRecord.starCount(
          game.winStarMask |
              (profile.levelRecord(game.level, game.controlMode).starMask & 8),
        )
      : null;

  /// Three or four stars on a classic level earn fireworks behind the result.
  bool get celebrateLevel =>
      game.finished && !game.paused && (levelResultStars ?? 0) >= 3;

  int get classicContinueLevel {
    var level = profile.classicLevel.clamp(1, ClassicLevels.count);
    while (level > 1 && !profile.isClassicLevelUnlocked(level)) {
      level--;
    }
    return level;
  }

  /// The next Classic level and the stars already earned on it.
  Widget classicLevelSummary(int level) => FittedBox(
    key: const ValueKey('menu-classic-level-summary'),
    fit: BoxFit.scaleDown,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Level $level',
          style: TextStyle(
            color: menuText,
            fontSize: 19,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        StarRow(
          profile.levelRecord(level, controlForMode(GameMode.classic)).starMask,
          count: 4,
          size: 18,
          dark: true,
        ),
      ],
    ),
  );

  int worldLevel(int index) => switch (arcadeModes[index]) {
    GameMode.classic =>
      tutorialActive && tutorialStep == TutorialStep.classicPlay
          ? 1
          : classicContinueLevel,
    _ => 1,
  };

  void prepareWorld(int index, {bool retry = false}) {
    if (adBusy) return;
    cancelResumeCountdown();
    if (game.finished) recordFinalResult();
    reviveDeclined = false;
    reviveError = null;
    coinDoubleError = null;
    analytics.selectMode(arcadeModes[index]);
    ticker.stop();
    previous = null;
    accumulator = 0;
    heartEffects.clear();
    carouselKey.currentState?.jumpTo(index);
    selectedMode = index;
    readyRetry = retry;
    playArmed = false;
    clearControls();
    recorded = newBest = briefing = false;
    game.setControlMode(controlForMode(arcadeModes[index]));
    game.cabinet = profile.cabinet;
    profile.applySurvivalUpgrades(game);
    game.cosmetic = profile.selectedBall;
    game.platformStyle = profile.selectedPlatform;
    game.cabinet = profile.cabinet;
    game.haloJoystick = profile.haloJoystick;
    game.levelStarAlreadyOwned = profile.hasCollectedLevelStar(
      worldLevel(index),
    );
    profile.applyInfiniteStart(game, tutorial: tutorialActive);
    game.start(
      gameMode: arcadeModes[index],
      levelNumber: worldLevel(index),
      waitForInput: true,
    );
    game.inputLocked = !tutorialBoard;
    tutorialRun = tutorialActive && tutorialStep.inInfinite && game.infinite
        ? TutorialRun(game, profile.tutorial, tutorialChanged)
        : null;
    tutorialRun?.configure();
    observedLives = game.lives;
    syncMusic();
    frame.value++;
  }

  Future<void> home() async {
    if (returning || adBusy) return;
    if (game.finished) recordFinalResult();
    profile.bankLevelStar(game);
    profile.bankCoins(game);
    final index = game.winterChallenge
        ? selectedMode
        : arcadeModes.indexOf(game.mode);
    setState(() {
      returning = true;
      cancelResumeCountdown();
      clearControls();
      game.setPaused(true);
      ticker.stop();
      heartEffects.clear();
    });
    syncMusic();
    if (MediaQuery.disableAnimationsOf(context)) {
      entrance.value = 0;
    } else {
      try {
        await entrance.reverse().orCancel;
      } on TickerCanceled {
        return;
      }
    }
    if (!mounted) return;
    setState(() {
      prepareWorld(
        tutorialOnLevels
            ? 1
            : index < 0
            ? 0
            : index,
      );
      returning = false;
    });
    unawaited(widget.cloudProgress?.sync());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(widget.cloudProgress?.sync());
      unawaited(refreshDailyPrizeDate());
    }
    if (state == AppLifecycleState.paused) {
      // The OS may end the process while in the background.
      unawaited(
        game.finished && offeringRevive && !adBusy
            ? (game.merging
                  ? profile.saveProvisionalMerge(game)
                  : profile.saveProvisionalInfinite(game))
            : profile.save(),
      );
    }
    if (state != AppLifecycleState.resumed && game.started && !game.finished) {
      unawaited(profile.saveTutorial());
      if (game.waitingForInput) {
        clearControls();
        return;
      }
      setState(() {
        cancelResumeCountdown();
        clearControls();
        game.setPaused(true);
        ticker.stop();
      });
    }
    syncMusic();
  }

  @override
  void dispose() {
    cancelResumeCountdown();
    winterTimer?.cancel();
    game.onInputStarted = null;
    if ((game.infinite || game.merging || game.winterChallenge) &&
        game.finished)
      recordFinalResult();
    reviveAds.dispose();
    profile.bankLevelStar(game);
    profile.bankCoins(game);
    unawaited(profile.saveTutorial());
    WidgetsBinding.instance.removeObserver(this);
    HardwareKeyboard.instance.removeHandler(onKey);
    unawaited(feedback.updateMusic(track: null, playing: false));
    ticker.dispose();
    entrance.dispose();
    heartEffects.clear();
    frame.dispose();
    hud.dispose();
    backdrop.dispose();
    menuScene.dispose();
    feedback.dispose();
    widget.cloudProgress?.dispose();
    super.dispose();
  }

  /// Foreground follows the currently visible Infinite background.
  Color get chromeInk => infiniteBoardInk(game, const Offset(180, 500));

  TextStyle label([Color color = ink]) => TextStyle(
    fontSize: 10,
    letterSpacing: 1.8,
    fontWeight: FontWeight.w700,
    color: color,
  );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: backLeavesApp,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) handleBack();
    },
    child: playScreen(context),
  );

  /// System back leaves the app only from the mode menu.
  bool get backLeavesApp =>
      !playArmed &&
      game.waitingForInput &&
      !returning &&
      !adBusy &&
      entrance.isDismissed;

  /// Back pauses a live run; from a paused, armed or finished board it
  /// returns to the menu (recording any finished result) instead of exiting.
  void handleBack() {
    if (adBusy || returning) return;
    if (game.started &&
        !game.finished &&
        !game.paused &&
        !game.waitingForInput) {
      pause();
      return;
    }
    unawaited(home());
  }

  List<int> get twoFingerHintSides =>
      tutorialBoard && tutorialStep == TutorialStep.controls
      ? const [0]
      : const [0, 1];

  Widget? tutorialOverlay() {
    if (!tutorialActive ||
        tutorialSheetOpen ||
        returning ||
        game.paused ||
        game.finished)
      return null;
    final step = tutorialStep;
    final guidedPlay = tutorialBoard && step.scripted && game.infinite;
    final objective =
        tutorialBoard &&
        step == TutorialStep.classicPlay &&
        game.mode == GameMode.classic &&
        game.waitingForInput;
    final menu = !tutorialBoard && game.waitingForInput && entrance.isDismissed;
    if (!guidedPlay && !objective && !menu) return null;
    // The boss card introduces the fight, then clears the sky for it.
    if (guidedPlay &&
        step == TutorialStep.boss &&
        (game.boss?.phase ?? BossPhase.arriving) != BossPhase.arriving)
      return null;
    final twoFinger = game.controlMode == ControlMode.twoFinger;
    final desktop = switch (Theme.of(context).platform) {
      TargetPlatform.linux ||
      TargetPlatform.macOS ||
      TargetPlatform.windows => true,
      _ => false,
    };
    final controlsText = game.oneFinger
        ? game.haloJoystick
              ? 'Touch anywhere on the board. Drag sideways to tilt, up or down to lift. The Halo hides when you release.'
              : 'Drag the thumb pad: sideways to tilt, up or down to lift. Hold still to keep the height.'
        : 'Drag up or down on the left or right side. Move both sides to lift; move one to tilt.';
    final (String title, IconData icon, String message) = menu
        ? step.inShop
              ? (
                  'Gear Shop',
                  Icons.storefront_rounded,
                  'Coins buy balls, platforms and permanent Infinite upgrades. A gold dot on Shop means you can afford something new. Open Shop.',
                )
              : tutorialOnLevels
              ? (
                  'Classic levels',
                  Icons.route_rounded,
                  'Complete Classic levels and earn stars. Tap All levels.',
                )
              : step == TutorialStep.dailyChallenge
              ? (
                  'Daily Challenge',
                  Icons.today_rounded,
                  'Daily Challenge: a new board each day. Earn stars and beat your best. Tap Daily to finish.',
                )
              : (
                  'Back to the tutorial',
                  Icons.play_arrow_rounded,
                  'Your Infinite lessons pick up where you left off. Tap Play.',
                )
        : switch (step) {
            TutorialStep.controls when twoFinger => (
              desktop ? 'Tilt one end' : 'Tilt with one thumb',
              Icons.swipe_vertical_rounded,
              desktop
                  ? 'Press S or ↓ to lower one end. The ball rolls toward that side.'
                  : 'Drag down on the highlighted left side. The ball rolls toward the lower end.',
            ),
            TutorialStep.controlsLift when twoFinger => (
              desktop ? 'Lift both ends' : 'Lift with both thumbs',
              Icons.arrow_upward_rounded,
              desktop
                  ? 'Hold W and ↑ together to lift both ends.'
                  : 'Drag both sides up together. Keep the platform level to steady the ball.',
            ),
            TutorialStep.controlsRegrab when twoFinger => (
              desktop ? 'Release and lift again' : 'Release and grab again',
              Icons.touch_app_rounded,
              desktop
                  ? 'Let go of both keys, then hold W and ↑ again.'
                  : 'Lift both thumbs off the screen. Grab both sides again and drag.',
            ),
            TutorialStep.controls ||
            TutorialStep.controlsLift ||
            TutorialStep.controlsRegrab => (
              'Move the platform',
              Icons.open_with_rounded,
              controlsText,
            ),
            TutorialStep.heartsHoles => (
              'Dodge the holes',
              Icons.favorite_rounded,
              twoFinger
                  ? 'Lower the side away from the hole to steer around it. A fall costs 1 heart.'
                  : 'Avoid holes. A fall costs 1 heart, and the run ends when they run out. Steer around this one.',
            ),
            TutorialStep.heartsFeedback => (
              'Hearts',
              Icons.favorite_rounded,
              game.misses > 0
                  ? 'One heart lost. Keep going; your hearts sit top left.'
                  : 'Nicely dodged. Keep going and protect your hearts.',
            ),
            TutorialStep.coins => (
              'Grab the coin',
              Icons.toll_rounded,
              twoFinger
                  ? 'Level the platform when the ball lines up with the coin. Collect it to spend in the Shop.'
                  : 'Collect coins. They fill your wallet for the Shop.',
            ),
            TutorialStep.coinsFeedback => (
              'Coin saved',
              Icons.toll_rounded,
              'Coin saved. Spend it later. Coins are kept even when a run ends.',
            ),
            TutorialStep.shield => (
              'Shield',
              Icons.shield_rounded,
              'Shield protects you from danger for a few seconds. Grab the blue pickup.',
            ),
            TutorialStep.shieldFeedback => (
              'Protected',
              Icons.shield_rounded,
              'Protected! Watch the blue ring around your ball.',
            ),
            TutorialStep.magnet => (
              'Magnet',
              Icons.attractions_rounded,
              'Collect the red-and-blue magnet. It pulls nearby rewards toward you.',
            ),
            TutorialStep.magnetFeedback => (
              'Magnet on',
              Icons.attractions_rounded,
              'The magnet icon and seconds show how long the pickup lasts.',
            ),
            TutorialStep.metrics => (
              'Climb for points',
              Icons.trending_up_rounded,
              'Climb higher. Grow your score.',
            ),
            TutorialStep.combo => (
              'Multiplier bolt',
              Icons.bolt_rounded,
              'Collect the violet lightning bolt. Bolts multiply your points.',
            ),
            TutorialStep.comboFeedback => (
              'Combo',
              Icons.bolt_rounded,
              'Collect lightning bolts to grow your Combo. A lost heart resets it.',
            ),
            TutorialStep.boss => (
              'Boss incoming',
              Icons.local_fire_department_rounded,
              'Bosses arrive as your score climbs. This practice boss is gentle: slip between its bullets and leave the marked laser lines until its timer ends.',
            ),
            TutorialStep.bossFeedback => (
              'Boss cleared',
              Icons.emoji_events_rounded,
              'Real bosses hit harder and stay longer. Next: 45 seconds of free play.',
            ),
            TutorialStep.classicPlay => (
              'Level 1',
              Icons.flag_rounded,
              twoFinger
                  ? 'Lift both ends and tilt to reach glowing targets 1–10 in order. Avoid dark holes.'
                  : game.oneFinger
                  ? game.haloJoystick
                        ? 'Same floating Halo controls. Lift to glowing holes in order, 1–10. Avoid dark holes. Drag anywhere to begin.'
                        : 'Same thumb-pad controls. Lift to glowing holes in order, 1–10. Avoid dark holes. Drag to begin.'
                  : 'Reach glowing holes in order, 1–10. Avoid dark holes. Drag on either side to begin.',
            ),
            _ => ('', Icons.school_rounded, ''),
          };
    if (message.isEmpty) return null;
    return TutorialSpotlight(
      key: const ValueKey('onboarding-spotlight'),
      title: title,
      icon: icon,
      badge:
          !menu &&
              (step == TutorialStep.coins || step == TutorialStep.coinsFeedback)
          ? const CoinIcon(size: 30)
          : null,
      lesson: step.lesson,
      lessons: TutorialStep.lessons,
      message: message,
      onSkip: skipTutorial,
      listenable: frame,
      blockOutside: menu,
      bottomInset: guidedPlay || objective
          ? OneFingerControls.heightFor(game) + 12
          : 100,
      messageTop: guidedPlay || objective
          ? MediaQuery.paddingOf(context).top + 118
          : null,
      targets: (layer) {
        final result = <Rect>[];
        void ui(GlobalKey key) {
          final r = tutorialTarget(key, layer);
          if (r != null) result.add(r);
        }

        final board = boardKey.currentContext?.findRenderObject() as RenderBox?;
        void boardPoint(Offset at, double radius) {
          if (board == null || !board.hasSize) return;
          final viewport = boardViewport(board.size);
          final point = layer.globalToLocal(
            board.localToGlobal(viewport.project(at)),
          );
          result.add(
            Rect.fromCircle(center: point, radius: radius * viewport.scale),
          );
        }

        void worldPoint(double x, double y, [double radius = 22]) =>
            boardPoint(Offset(x, game.screenY(y)), radius);

        void controls() {
          if (game.boardTilt) {
            ui(boardKey);
            return;
          }
          if (game.bottomControls) {
            ui(analogKey);
            return;
          }
          if (board == null || !board.hasSize) return;
          if (game.oneFinger) {
            if (game.haloJoystick) {
              final top = layer.globalToLocal(board.localToGlobal(Offset.zero));
              result.add(top & board.size);
              return;
            }
            final top = layer.globalToLocal(
              board.localToGlobal(
                Offset(
                  12,
                  board.size.height -
                      OneFingerControls.heightFor(game) -
                      ((boardKey.currentWidget as PivotBoard?)?.bottomPadding ??
                          0) +
                      10,
                ),
              ),
            );
            result.add(
              top &
                  Size(
                    board.size.width - 24,
                    OneFingerControls.extendedHeightFor(
                          game,
                          (boardKey.currentWidget as PivotBoard?)
                                  ?.bottomPadding ??
                              0,
                        ) -
                        20,
                  ),
            );
          } else if (twoFinger) {
            final viewport = boardViewport(board.size);
            for (final side in twoFingerHintSides) {
              final anchor = TwoFingerFeedbackPainter.halfCenter(
                viewport,
                game,
                side,
              );
              result.add(
                Rect.fromCircle(
                  center: layer.globalToLocal(board.localToGlobal(anchor)),
                  radius: 28,
                ),
              );
            }
          } else {
            worldPoint(20, game.left, 28);
            worldPoint(340, game.right, 28);
          }
        }

        if (objective) {
          final hole = game.activeHole;
          if (hole != null) worldPoint(hole.x, hole.y);
          controls();
        } else if (menu) {
          ui(
            step.inShop
                ? shopOriginKey
                : tutorialOnLevels
                ? tutorialLevelsKey
                : step == TutorialStep.dailyChallenge
                ? tutorialDailyKey
                : tutorialPlayKey,
          );
        } else {
          switch (step) {
            case TutorialStep.controls ||
                TutorialStep.controlsLift ||
                TutorialStep.controlsRegrab:
              controls();
            case TutorialStep.heartsHoles:
              if (tutorialRun?.hole case final hole?)
                worldPoint(hole.x, hole.y);
              ui(tutorialHeartsKey);
            case TutorialStep.heartsFeedback:
              ui(tutorialHeartsKey);
            case TutorialStep.coins:
              if (tutorialRun?.coin case final coin?)
                worldPoint(coin.x, coin.y);
            case TutorialStep.coinsFeedback:
              ui(tutorialCoinsKey);
            case TutorialStep.shield ||
                TutorialStep.magnet ||
                TutorialStep.combo:
              if (tutorialRun?.pickup case final item?)
                worldPoint(item.x, item.y);
            case TutorialStep.shieldFeedback:
              worldPoint(game.ballX, game.ballY, 28);
            case TutorialStep.magnetFeedback:
              worldPoint(game.ballX, game.ballY - 35, 40);
            case TutorialStep.metrics || TutorialStep.comboFeedback:
              ui(tutorialScoreKey);
            case TutorialStep.boss:
              if (game.boss case final boss?)
                boardPoint(Offset(boss.position.x, boss.position.y), 50);
            default:
              break;
          }
        }
        return result;
      },
    );
  }

  String get hudScore => game.mode == GameMode.classic
      ? '${game.completed}/10'
      : formatCompactScore(game.score);

  Widget wideBoardChrome() => Align(
    alignment: Alignment.topCenter,
    child: Padding(
      padding: const EdgeInsets.only(top: 10),
      child: SizedBox(
        width: math.min(1280, MediaQuery.sizeOf(context).width * .8),
        height: 80,
        child: AnimatedBuilder(
          animation: Listenable.merge([hud, backdrop]),
          builder: (context, _) {
            final detail = TextStyle(
              color: menuText,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            );
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.topLeft,
                    child: Row(
                      children: [
                        SizedBox(
                          key: tutorialHeartsKey,
                          child: game.practice
                              ? null
                              : Semantics(
                                  key: const ValueKey('board-hearts'),
                                  label:
                                      '${game.lives} of ${game.heartCapacity} hearts remaining',
                                  excludeSemantics: true,
                                  child: Row(
                                    children: [
                                      for (
                                        var i = 0;
                                        i < game.heartCapacity;
                                        i++
                                      )
                                        Icon(
                                          i < game.lives
                                              ? Icons.favorite_rounded
                                              : Icons.favorite_border_rounded,
                                          key: ValueKey('board-heart-$i'),
                                          size: 22,
                                          color: i < game.lives
                                              ? const Color(0xFFEF6958)
                                              : menuMuted,
                                        ),
                                    ],
                                  ),
                                ),
                        ),
                        const SizedBox(width: 20),
                        AnimatedOpacity(
                          opacity: bossHidesHud ? 0 : 1,
                          duration: const Duration(milliseconds: 250),
                          child: IgnorePointer(
                            key: tutorialScoreKey,
                            child: Column(
                              key: const ValueKey('board-hud'),
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  hudScore,
                                  key: game.infinite
                                      ? const ValueKey('infinite-score')
                                      : null,
                                  style: TextStyle(
                                    color: menuText,
                                    fontSize: scoreFontSize(32, hudScore),
                                    height: 1.1,
                                    fontWeight: FontWeight.w800,
                                    fontFamily: 'monospace',
                                  ),
                                ),
                                if (game.infinite)
                                  Text(
                                    '${game.survival.combo}×${game.survival.combo == InfiniteTuning.maxCombo ? ' MAX' : ''}',
                                    style: detail,
                                  )
                                else if (game.merging) ...[
                                  Text(
                                    'TOP ${formatMergeNumber(game.mergeRun.highest)}',
                                    style: detail,
                                  ),
                                  MergeStatus(
                                    run: game.mergeRun,
                                    color: menuText,
                                  ),
                                ] else
                                  Text(
                                    game.practice
                                        ? 'PRACTICE · ${formatRunTime(game.elapsed)}'
                                        : game.winterChallenge
                                        ? 'STARRY ASCENT · ${game.target.clamp(1, 10)}/10'
                                        : game.daily
                                        ? 'L${game.level} · TARGET ${game.target.clamp(1, 10)}/10 · ${formatRunTime(game.elapsed)}'
                                        : 'LEVEL ${game.level} · ${formatRunTime(game.elapsed)}',
                                    style: detail,
                                  ),
                                if (game.mode == GameMode.classic &&
                                    !game.winterChallenge)
                                  Row(
                                    key: const ValueKey(
                                      'classic-bonus-star-status',
                                    ),
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.star_rounded,
                                        color: menuGold,
                                        size: 16,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        game.levelStarAlreadyOwned
                                            ? 'COLLECTED'
                                            : game.levelStarCollected
                                            ? 'WIN TO KEEP'
                                            : 'BONUS STAR',
                                        style: detail,
                                      ),
                                    ],
                                  ),
                                if ((game.infinite || game.merging) &&
                                    !offeringRevive)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 6),
                                    child: coinChip(menuText),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 24),
                IconButton.filledTonal(
                  key: const ValueKey('board-pause'),
                  tooltip: game.paused ? 'Resume' : 'Pause',
                  onPressed: uiAction(context, pause),
                  style: IconButton.styleFrom(
                    fixedSize: const Size.square(64),
                    backgroundColor: menuRaised,
                    foregroundColor: menuText,
                  ),
                  icon: Icon(
                    game.paused
                        ? Icons.play_arrow_rounded
                        : Icons.pause_rounded,
                    size: 32,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    ),
  );

  /// A boss fight clears score, combo and coins from the HUD so the attacks
  /// read clearly; they return when the boss leaves. Hearts stay visible.
  bool get bossHidesHud => game.infinite && game.boss != null;

  /// Infinite's coin counter under the combo; [ink] is the HUD text color.
  Widget coinChip(Color ink) => KeyedSubtree(
    key: tutorialCoinsKey,
    child: InfiniteCoinChip(
      key: const ValueKey('run-coins'),
      wallet: profile.wallet,
      collected: game.coinsCollected,
      unlimited: profile.unlimitedCoins,
      ink: ink,
      sinceCoin: game.lastCoinAge,
      reducedMotion: MediaQuery.disableAnimationsOf(context),
    ),
  );

  Widget boardChrome() {
    if (!tutorialBoard && game.waitingForInput) {
      if (!playArmed) return const SizedBox();
      return Center(
        child: IgnorePointer(
          child: Container(
            constraints: const BoxConstraints(maxWidth: 360),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            decoration: BoxDecoration(
              color: const Color(0xB3121419),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: const Color(0x26FFFFFF)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.touch_app_rounded,
                  color: Color(0xFFA9CBEF),
                  size: 32,
                ),
                const SizedBox(height: 12),
                Text(
                  startInstruction,
                  key: const ValueKey('start-control-prompt'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 18,
                    color: Color(0xFFF4F5F7),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Your run starts when you move.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: Color(0xFFBFC3CB)),
                ),
              ],
            ),
          ),
        ),
      );
    }
    if (tutorialActive &&
        tutorialStep == TutorialStep.classicPlay &&
        game.waitingForInput)
      return const SizedBox();
    if (game.waitingForInput && !(tutorialActive && tutorialStep.inInfinite)) {
      if (game.mode != GameMode.classic) return const SizedBox();
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: SizedBox(
              width: 240,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FilledButton.icon(
                    key: const ValueKey('choose-level'),
                    onPressed: uiAction(context, selectLevel),
                    icon: const Icon(Icons.grid_view_rounded, size: 18),
                    label: const Text('Choose Level'),
                  ),
                  const SizedBox(height: 8),
                  IgnorePointer(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: menuPanel.withAlpha(235),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        'Level ${game.level}',
                        key: const ValueKey('board-level-name'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: menuText,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    if (usesWideStage(MediaQuery.sizeOf(context))) return wideBoardChrome();
    return Align(
      alignment: Alignment.topCenter,
      child: Padding(
        // Clear of notches that report little or no inset in immersive mode.
        padding: const EdgeInsets.fromLTRB(16, 22, 16, 0),
        child: AnimatedBuilder(
          animation: Listenable.merge([hud, backdrop]),
          builder: (context, _) {
            final color = game.infinite
                ? infiniteBoardInk(game, const Offset(110, 60))
                : chromeInk;
            // Classic shows target progress; score-based modes keep their score.
            final detail = TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            );
            return LayoutBuilder(
              builder: (context, constraints) {
                final sideWidth = math.min(72.0, constraints.maxWidth * .25);
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      key: tutorialHeartsKey,
                      width: sideWidth,
                      child: game.practice
                          ? null
                          : Padding(
                              padding: const EdgeInsets.only(top: 10),
                              child: Semantics(
                                key: const ValueKey('board-hearts'),
                                label:
                                    '${game.lives} of ${game.heartCapacity} hearts remaining',
                                excludeSemantics: true,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      for (
                                        var i = 0;
                                        i < game.heartCapacity;
                                        i++
                                      )
                                        Icon(
                                          i < game.lives
                                              ? Icons.favorite_rounded
                                              : Icons.favorite_border_rounded,
                                          key: ValueKey('board-heart-$i'),
                                          size: 20,
                                          color: i < game.lives
                                              ? const Color(0xFFEF6958)
                                              : color.withAlpha(130),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                    ),
                    Expanded(
                      child: AnimatedOpacity(
                        opacity: bossHidesHud ? 0 : 1,
                        duration: const Duration(milliseconds: 250),
                        child: IgnorePointer(
                          key: tutorialScoreKey,
                          child: Column(
                            key: const ValueKey('board-hud'),
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  hudScore,
                                  key: game.infinite
                                      ? const ValueKey('infinite-score')
                                      : null,
                                  style: TextStyle(
                                    color: color,
                                    fontSize: scoreFontSize(30, hudScore),
                                    height: 1.15,
                                    fontWeight: FontWeight.w800,
                                    fontFamily: 'monospace',
                                  ),
                                ),
                              ),
                              if (game.infinite)
                                Text(
                                  '${game.survival.combo}×${game.survival.combo == InfiniteTuning.maxCombo ? ' MAX' : ''}',
                                  style: detail,
                                )
                              else if (game.merging) ...[
                                Text(
                                  'TOP ${formatMergeNumber(game.mergeRun.highest)}',
                                  style: detail,
                                ),
                                MergeStatus(run: game.mergeRun, color: color),
                              ] else
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    game.winterChallenge
                                        ? 'STARRY ASCENT · ${formatRunTime(game.elapsed)}'
                                        : game.mode == GameMode.classic
                                        ? 'LEVEL ${game.level} · ${formatRunTime(game.elapsed)}'
                                        : game.practice
                                        ? 'PRACTICE · ${formatRunTime(game.elapsed)}'
                                        : 'L${game.level} · TARGET ${game.target.clamp(1, 10)}/10 · ${formatRunTime(game.elapsed)}',
                                    maxLines: 1,
                                    style: detail,
                                  ),
                                ),
                              if (game.mode == GameMode.classic &&
                                  !game.winterChallenge)
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Row(
                                    key: const ValueKey(
                                      'classic-bonus-star-status',
                                    ),
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        game.levelStarAlreadyOwned ||
                                                game.levelStarCollected
                                            ? Icons.star_rounded
                                            : Icons.star_outline_rounded,
                                        size: 16,
                                        color: const Color(0xFFE9B853),
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        game.levelStarAlreadyOwned
                                            ? 'COLLECTED'
                                            : game.levelStarCollected
                                            ? 'WIN TO KEEP'
                                            : 'BONUS STAR',
                                        style: detail.copyWith(fontSize: 10),
                                      ),
                                    ],
                                  ),
                                ),
                              if ((game.infinite || game.merging) &&
                                  !offeringRevive)
                                Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: coinChip(color),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: sideWidth,
                      child: Align(
                        alignment: Alignment.topRight,
                        child: IconButton.filledTonal(
                          key: const ValueKey('board-pause'),
                          tooltip: game.paused ? 'Resume' : 'Pause',
                          onPressed: uiAction(context, pause),
                          style: IconButton.styleFrom(
                            backgroundColor: color.withAlpha(24),
                            foregroundColor: color,
                          ),
                          icon: Icon(
                            game.paused
                                ? Icons.play_arrow_rounded
                                : Icons.pause_rounded,
                            size: 22,
                            color: color,
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }

  static const worldColors = [
    Color(0xFFE9E9DC),
    Color(0xFFF1E4C8),
    Color(0xFFE4E3F1),
  ];

  String worldTitle(int index) => switch (index) {
    0 => 'Infinite',
    1 => 'Classic',
    _ => 'Number Merge',
  };

  String worldSubtitle(int index) => switch (index) {
    0 => 'NO FINISH LINE. FIND YOUR FLOW.',
    1 => 'REACH EVERY TARGET. EARN EVERY STAR.',
    _ => 'SMALL NUMBERS. BIG POSSIBILITIES.',
  };

  String get startInstruction => switch (game.controlMode) {
    ControlMode.analog => 'Touch a joystick to play',
    ControlMode.tiltLift => 'Drag sideways to play',
    ControlMode.boardTilt => 'Drag on the board to tilt',
    ControlMode.oneFinger =>
      game.haloJoystick
          ? 'Drag anywhere to play'
          : 'Drag the thumb area to play',
    ControlMode.twoFinger => 'Drag either side to play',
  };

  bool playArmed = false;

  final Map<int, BalanceGame> _themedPreviews = {};

  /// Frozen boards reflect the equipped ball, without advancing any simulation.
  BalanceGame themedPreview(int index) {
    final existing = _themedPreviews[index];
    if (existing != null &&
        existing.level == worldLevel(index) &&
        existing.cosmetic == profile.selectedBall &&
        existing.cabinet == profile.cabinet &&
        existing.controlMode == controlForMode(arcadeModes[index]) &&
        existing.haloJoystick == profile.haloJoystick &&
        existing.levelStarAlreadyOwned ==
            profile.hasCollectedLevelStar(worldLevel(index)) &&
        existing.platformStyle == profile.selectedPlatform)
      return existing;
    return _themedPreviews[index] = BalanceGame(seed: index + 1)
      ..cosmetic = profile.selectedBall
      ..cabinet = profile.cabinet
      ..platformStyle = profile.selectedPlatform
      ..haloJoystick = profile.haloJoystick
      ..levelStarAlreadyOwned = profile.hasCollectedLevelStar(worldLevel(index))
      ..setControlMode(controlForMode(arcadeModes[index]))
      ..start(
        gameMode: arcadeModes[index],
        levelNumber: worldLevel(index),
        waitForInput: true,
      );
  }

  Widget world(BuildContext context, int index, Animation<double> drift) {
    final active = index == selectedMode;
    final visibility =
        1 -
        ((carouselKey.currentState?.page ?? selectedMode.toDouble()) - index)
            .abs()
            .clamp(0.0, 1.0);
    final board = active
        ? IgnorePointer(
            ignoring: !tutorialBoard && !playArmed && game.waitingForInput,
            child: PivotBoard(
              key: boardKey,
              game: game,
              frame: frame,
              twoFingerHintSides: twoFingerHintSides,
              fillWidth: expansion,
              fitHeight: MediaQuery.viewPaddingOf(context).horizontal > 0,
              bottomInset:
                  controlStrip(game) +
                  bottomControlHeight(context) * expansion +
                  MediaQuery.paddingOf(context).bottom * expansion,
              bottomPadding: MediaQuery.paddingOf(context).bottom * expansion,
              overlay: Padding(
                // The board extends behind the status bar; its HUD stays below it.
                padding: EdgeInsets.only(
                  top: MediaQuery.paddingOf(context).top * expansion,
                  left: MediaQuery.paddingOf(context).left,
                  right: MediaQuery.paddingOf(context).right,
                ),
                child: boardChrome(),
              ),
              dimUntilInput:
                  game.waitingForInput &&
                  (tutorialBoard || playArmed) &&
                  !returning,
              showHint:
                  (tutorialBoard || playArmed) &&
                  !(tutorialBoard &&
                      tutorialStep.teachesControls &&
                      game.controlMode == ControlMode.twoFinger) &&
                  game.waitingForInput &&
                  !returning &&
                  (playArmed || entrance.isDismissed),
            ),
          )
        : Opacity(
            opacity: 1 - expansion,
            child: IgnorePointer(
              child: Column(
                children: [
                  Expanded(
                    child: RepaintBoundary(
                      child: CustomPaint(
                        key: ValueKey('mode-preview-$index'),
                        painter: ModeWorldPreview(themedPreview(index)),
                        child: const SizedBox.expand(),
                      ),
                    ),
                  ),
                  if (controlStrip(game) > 0)
                    SizedBox(height: controlStrip(game)),
                ],
              ),
            ),
          );
    return Stack(
      fit: StackFit.expand,
      children: [
        Opacity(
          opacity: 1 - chromeOpacity,
          child: LayoutBuilder(
            builder: (context, bounds) => OverflowBox(
              minHeight: math.max(200, bounds.maxHeight),
              maxHeight: math.max(200, bounds.maxHeight),
              child: board,
            ),
          ),
        ),
        if (chromeOpacity > 0)
          IgnorePointer(
            child: ExcludeSemantics(
              child: Opacity(
                opacity: chromeOpacity * visibility,
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: MenuBallStage(
                      profile.selectedBall,
                      drift,
                      mode: arcadeModes[index],
                      platform: profile.selectedPlatform,
                      reducedMotion: MediaQuery.disableAnimationsOf(context),
                    ),
                  ),
                ),
              ),
            ),
          ),
        // Classic's next level, or Infinite's endless mark, sits under the
        // floating rail on the stage pool that MenuBallStage lights, so it
        // swipes with its world.
        if (chromeOpacity > 0 &&
            (arcadeModes[index] == GameMode.classic ||
                arcadeModes[index] == GameMode.infinite))
          Opacity(
            opacity: chromeOpacity * visibility,
            child: LayoutBuilder(
              builder: (context, bounds) {
                final radius = math.min(
                  bounds.maxWidth * .17,
                  bounds.maxHeight * .19,
                );
                final desiredSummaryTop =
                    bounds.maxHeight * .47 + radius * 1.75;
                final summaryHeight = compactMenu ? 36.0 : 46.0;
                final screenSize = MediaQuery.sizeOf(context);
                // Match the tablet menu's larger controls, while reserving
                // enough room below the rail in short landscape windows.
                final levelScale = usesWideStage(screenSize)
                    ? math.min(
                        wideMenuScale(screenSize) * 1.25,
                        math.max(
                          1.0,
                          (bounds.maxHeight - desiredSummaryTop - 8) /
                              summaryHeight,
                        ),
                      )
                    : 1.0;
                final labelHeight = arcadeModes[index] == GameMode.classic
                    ? summaryHeight * levelScale
                    : math.min(
                        compactMenu ? 52.0 : 72.0,
                        (bounds.maxHeight * .2).clamp(36.0, 72.0),
                      );
                final summaryTop = math.min(
                  desiredSummaryTop,
                  math.max(0.0, bounds.maxHeight - labelHeight - 8),
                );
                return Stack(
                  children: [
                    Positioned(
                      left: 16,
                      right: 16,
                      top: summaryTop,
                      height: labelHeight,
                      child: arcadeModes[index] == GameMode.classic
                          ? ScaledMenuChrome(
                              scale: levelScale,
                              child: classicLevelSummary(worldLevel(index)),
                            )
                          : FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                '∞',
                                key: ValueKey('menu-infinite-mark'),
                                semanticsLabel: 'Endless',
                                style: TextStyle(
                                  color: menuSceneryText,
                                  fontSize: 72,
                                  fontWeight: FontWeight.w300,
                                  height: 1,
                                ),
                              ),
                            ),
                    ),
                  ],
                );
              },
            ),
          ),
      ],
    );
  }

  Widget bottomInput(double controlHeight) => SizedBox(
    key: analogKey,
    height: controlHeight,
    child: IgnorePointer(
      ignoring: !tutorialBoard && !playArmed && game.waitingForInput,
      child: Opacity(
        opacity: 1 - chromeOpacity,
        child: LayoutBuilder(
          builder: (context, bounds) => Stack(
            fit: StackFit.expand,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
                child: ControlGlass(
                  child: game.tiltLift
                      ? TiltLiftControls(game: game, frame: frame)
                      : AnalogControls(game: game, frame: frame),
                ),
              ),
              if ((tutorialBoard || playArmed) && game.waitingForInput)
                ControlHint(
                  sideways: game.tiltLift,
                  anchors: [
                    if (game.tiltLift)
                      Offset(bounds.maxWidth / 2, bounds.maxHeight / 2)
                    else ...[
                      Offset(62, bounds.maxHeight / 2),
                      Offset(bounds.maxWidth - 62, bounds.maxHeight / 2),
                    ],
                  ],
                ),
            ],
          ),
        ),
      ),
    ),
  );

  void playSelectedWorld() {
    if (returning ||
        !game.waitingForInput ||
        ModalRoute.of(context)?.isCurrent != true)
      return;
    setState(() {
      playArmed = true;
      game.inputLocked = false;
    });
    // Reveal the prepared board; simulation starts on the first control input.
    if (MediaQuery.disableAnimationsOf(context)) {
      entrance.value = 1;
    } else {
      entrance.forward();
    }
  }

  int savedWorldScore(int index) => switch (arcadeModes[index]) {
    GameMode.infinite => profile.infiniteBestScore,
    GameMode.merge2048 => profile.mergeBest,
    _ =>
      profile
          .levelRecord(worldLevel(index), controlForMode(arcadeModes[index]))
          .bestScore,
  };

  bool get compactMenu =>
      MediaQuery.sizeOf(context).height -
          MediaQuery.paddingOf(context).vertical <
      560;

  /// The tutorial's last lesson points at Daily; opening it finishes the tour.
  void openDaily() {
    if (tutorialActive && tutorialStep == TutorialStep.dailyChallenge) {
      skipTutorial();
    }
    unawaited(showDaily());
  }

  /// A mode tile puts that world on the Continue card without starting it,
  /// so Classic can still choose a level before Play.
  void chooseWorld(int index) {
    if (returning ||
        !game.waitingForInput ||
        ModalRoute.of(context)?.isCurrent != true)
      return;
    if (index == selectedMode) return;
    setState(() => prepareWorld(index));
  }

  IconData worldIcon(int index) => switch (arcadeModes[index]) {
    GameMode.infinite => Icons.all_inclusive_rounded,
    GameMode.classic => Icons.adjust_rounded,
    _ => Icons.bubble_chart_outlined,
  };

  String worldShortTitle(int index) =>
      arcadeModes[index] == GameMode.merge2048 ? 'Merge' : worldTitle(index);

  /// What a tile would continue: Classic's next level, otherwise the record.
  String worldTileDetail(int index) {
    if (arcadeModes[index] == GameMode.classic) {
      return 'Level ${worldLevel(index)}';
    }
    final best = savedWorldScore(index);
    if (best > 0) return 'Best ${formatCompactScore(best)}';
    return arcadeModes[index] == GameMode.infinite ? 'Endless' : 'New';
  }

  bool get dailyPlayedToday =>
      profile.dailyRecord(DailyChallenge.key(DateTime.now())).attempts > 0;

  /// Wallet and Classic stars on the left, daily prizes and settings on the
  /// right, and the wordmark beneath them when the screen has room.
  Widget menuHeader() {
    final stars = profile.totalStars;
    final bar = Row(
      children: [
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                WalletButton(profile: profile, onClosed: () => setState(() {})),
                const SizedBox(width: 8),
                Semantics(
                  label: '$stars Classic stars earned',
                  excludeSemantics: true,
                  child: Container(
                    key: const ValueKey('menu-star-total'),
                    padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
                    decoration: BoxDecoration(
                      color: menuGold.withAlpha(16),
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: menuGold.withAlpha(70)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.star_rounded, color: menuGold, size: 20),
                        const SizedBox(width: 5),
                        Text(
                          formatMenuScore(stars),
                          style: TextStyle(
                            color: menuGold,
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        if (showWinterEntry)
          MenuQuietButton(
            key: const ValueKey('winter-event-button'),
            icon: Icons.ac_unit_rounded,
            tooltip: 'Winter Arcade',
            onPressed: showWinterEvent,
          ),
        MenuQuietButton(
          key: dailyPrizesOriginKey,
          icon: Icons.redeem_outlined,
          tooltip: 'Daily prizes',
          badge: profile.dailyPrizeAvailable,
          onPressed: showDailyPrizes,
        ),
        MenuQuietButton(
          icon: Icons.tune_rounded,
          tooltip: 'Settings',
          onPressed: showSettings,
        ),
      ],
    );
    if (compactMenu) return Center(child: bar);
    return Column(
      children: [
        SizedBox(height: 48, child: bar),
        Expanded(
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              // Bold ROLL, thin gold RISE: the Montserrat wordmark.
              child: InkWell(
                onTap: showWinterEntry ? showWinterEvent : null,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: 'ROLL',
                            style: TextStyle(
                              color: menuSceneryText,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          TextSpan(
                            text: 'RISE',
                            style: TextStyle(
                              color: menuGold,
                              fontWeight: FontWeight.w200,
                            ),
                          ),
                        ],
                      ),
                      semanticsLabel: 'ROLLRISE',
                      style: const TextStyle(
                        fontFamily: 'RollriseTitle',
                        fontSize: 26,
                        letterSpacing: 3,
                        height: 1.15,
                      ),
                    ),
                    if (showWinterEntry) ...[
                      const SizedBox(height: 2),
                      const Text(
                        'WINTER ARCADE  ›',
                        style: TextStyle(
                          color: winterGold,
                          fontSize: 9,
                          letterSpacing: 2,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// The active mode grows into the row as its neighbors make room.
  Widget modeTiles(int selected, Color tint) {
    final height = compactMenu ? 54.0 : 64.0;
    final reduced = MediaQuery.disableAnimationsOf(context);
    return SizedBox(
      key: const ValueKey('mode-selector'),
      height: height,
      child: Row(
        children: [
          for (var mode = 0; mode < arcadeModes.length; mode++) ...[
            if (mode > 0) const SizedBox(width: 8),
            TweenAnimationBuilder<double>(
              tween: Tween<double>(end: mode == selected ? 1 : 0),
              duration: reduced
                  ? Duration.zero
                  : const Duration(milliseconds: 360),
              curve: const Cubic(.16, 1, .3, 1),
              builder: (context, emphasis, _) => Expanded(
                flex: (1000 + emphasis * 520).round(),
                child: MenuModeTile(
                  key: ValueKey('mode-$mode'),
                  selected: mode == selected,
                  emphasis: emphasis,
                  icon: worldIcon(mode),
                  title: worldShortTitle(mode),
                  detail: worldTileDetail(mode),
                  semanticLabel:
                      'Choose ${worldTitle(mode)}, ${worldTileDetail(mode)}',
                  tint: tint,
                  height: height - 8 * (1 - emphasis),
                  // The tutorial keeps its lessons on their own world.
                  onPressed: tutorialActive ? null : () => chooseWorld(mode),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget menuNavBar(Color tint) => SizedBox(
    height: compactMenu ? 50 : 54,
    child: MenuGlass(
      tint: tint,
      radius: 18,
      child: Row(
        children: [
          Expanded(
            child: KeyedSubtree(
              key: tutorialDailyKey,
              child: MenuNavItem(
                key: const ValueKey('mode-daily'),
                icon: Icons.today_outlined,
                label: 'Daily',
                // A gold dot until today's board has been played.
                badge: !dailyPlayedToday && !tutorialActive,
                hintLabel: 'New daily board',
                hintKey: 'daily-new-hint',
                onPressed:
                    tutorialActive &&
                        tutorialStep != TutorialStep.dailyChallenge
                    ? null
                    : openDaily,
              ),
            ),
          ),
          Expanded(
            child: KeyedSubtree(
              key: shopOriginKey,
              child: MenuNavItem(
                key: game.waitingForInput ? const ValueKey('board-shop') : null,
                icon: Icons.storefront_outlined,
                label: 'Shop',
                badge: profile.shopUpgradeAvailable,
                onPressed: showBallShop,
              ),
            ),
          ),
          Expanded(
            child: KeyedSubtree(
              key: achievementsOriginKey,
              child: MenuNavItem(
                icon: Icons.emoji_events_outlined,
                label: 'Achievements',
                badge: profile.achievementsReady > 0,
                hintLabel: 'Achievement rewards ready',
                hintKey: 'achievement-ready-hint',
                onPressed: showAchievements,
              ),
            ),
          ),
          Expanded(
            child: MenuNavItem(
              key: const ValueKey('menu-club'),
              icon: Icons.groups_outlined,
              label: 'Club',
              onPressed: showClub,
            ),
          ),
        ],
      ),
    ),
  );

  /// The Continue card's words and Play, then the mode selector and bottom bar.
  Widget menuFooter() {
    final index = selectedMode;
    final classic = arcadeModes[index] == GameMode.classic;
    final landscape = usesLandscapeMenu(MediaQuery.sizeOf(context));
    final tint = BallWorld.of(profile.selectedBall).accent;
    return Align(
      alignment: landscape ? Alignment.center : Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            mainAxisSize: landscape ? MainAxisSize.min : MainAxisSize.max,
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              SizedBox(
                height: compactMenu ? 26 : 34,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    worldTitle(index),
                    key: const ValueKey('selected-mode-title'),
                    style: TextStyle(
                      color: menuSceneryText,
                      fontSize: 28,
                      fontWeight: FontWeight.w500,
                      letterSpacing: -.4,
                    ),
                  ),
                ),
              ),
              SizedBox(
                height: compactMenu ? 16 : 20,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    worldSubtitle(index),
                    key: const ValueKey('selected-mode-subtitle'),
                    style: TextStyle(
                      color: menuSceneryMuted,
                      fontSize: 11,
                      letterSpacing: 1,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
              SizedBox(
                height: 44,
                child: classic
                    ? Center(
                        child: FractionallySizedBox(
                          widthFactor: .62,
                          child: Tooltip(
                            key: tutorialLevelsKey,
                            message: 'Level ${worldLevel(index)}',
                            child: MenuActionButton(
                              key: const ValueKey('choose-level'),
                              label: 'All levels',
                              icon: Icons.route_rounded,
                              tooltip: 'All levels',
                              height: 38,
                              tint: tint,
                              onPressed: selectLevel,
                            ),
                          ),
                        ),
                      )
                    : MenuBestScore(score: savedWorldScore(index)),
              ),
              const SizedBox(height: 6),
              KeyedSubtree(
                key: tutorialPlayKey,
                child: PremiumPlayButton(
                  height: compactMenu ? 56 : 64,
                  label: classic ? 'PLAY LEVEL ${worldLevel(index)}' : 'PLAY',
                  key: game.waitingForInput
                      ? const ValueKey('menu-play')
                      : null,
                  onPressed: !game.waitingForInput || returning
                      ? null
                      : playSelectedWorld,
                ),
              ),
              SizedBox(height: compactMenu ? 8 : 10),
              modeTiles(index, tint),
              SizedBox(height: compactMenu ? 6 : 8),
              menuNavBar(tint),
              SizedBox(height: compactMenu ? 4 : 6),
            ],
          ),
        ),
      ),
    );
  }

  Widget playScreen(BuildContext context) => Scaffold(
    body: MenuMotion(
      enabled:
          !tutorialBoard && !playArmed && game.waitingForInput && !returning,
      builder: (context, drift, reveal) => ModeCarousel(
        key: carouselKey,
        selected: selectedMode,
        expansion: expansion,
        controlInset: controlStrip(game),
        worldBuilder: (context, index) => world(context, index, drift),
        builder: (context, worlds, page) {
          final low = page.floor().clamp(0, arcadeModes.length - 1),
              high = page.ceil().clamp(0, arcadeModes.length - 1);
          // The mode whose living scene fills the menu behind the stage.
          final backdropMode =
              arcadeModes[page.round().clamp(0, arcadeModes.length - 1)];
          final reducedMotion = MediaQuery.disableAnimationsOf(context);
          final background = Color.lerp(
            Color.lerp(
              worldColors[low],
              BallWorld.of(game.cosmetic).surround,
              .85,
            ),
            Color.lerp(
              worldColors[high],
              BallWorld.of(game.cosmetic).surround,
              .85,
            ),
            page - page.floor(),
          )!;
          final ready =
              game.waitingForInput && !returning && entrance.isDismissed;
          final window = MediaQuery.sizeOf(context);
          final landscapeMenu = usesLandscapeMenu(window);
          const compactHeaderHeight = 64.0, compactFooterHeight = 272.0;
          // Short landscape windows must fit both the header and footer after
          // scaling, including the device's safe insets.
          final menuScale = compactMenu && landscapeMenu
              ? math.min(
                  wideMenuScale(window),
                  (window.height -
                          MediaQuery.paddingOf(context).vertical -
                          compactHeaderHeight) /
                      compactFooterHeight,
                )
              : wideMenuScale(window);
          final menuFooterWidth = 460.0 * menuScale;
          final menuHeaderHeight = compactMenu
              ? compactHeaderHeight
              : 88.0 * menuScale;
          final headerHeight = menuHeaderHeight * (1 - expansion);
          final menuFooterHeight = compactMenu
              ? compactFooterHeight
              : 310.0 * menuScale;
          final menuGap = compactMenu ? 4.0 : 12.0;
          final controlHeight = bottomControlHeight(context);
          // The open stage between header and footer, where the backdrop keeps
          // its lively actors clear of the menu text.
          final insets = MediaQuery.paddingOf(context);
          final open = 1 - expansion;
          final stageTop = insets.top * open + headerHeight + menuGap * open;
          final backdropStage = landscapeMenu
              ? Rect.fromLTRB(
                  0,
                  stageTop,
                  window.width - menuFooterWidth * open,
                  window.height - insets.bottom * open,
                )
              : Rect.fromLTRB(
                  0,
                  stageTop,
                  window.width,
                  window.height -
                      insets.bottom * open -
                      (menuFooterHeight + menuGap) * open,
                );
          final stageBackground = Color.lerp(
            background,
            menuSceneryShade,
            chromeOpacity,
          )!;
          final stageBrightness = ThemeData.estimateBrightnessForColor(
            stageBackground,
          );
          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle(
              statusBarColor: Colors.transparent,
              statusBarBrightness: stageBrightness,
              statusBarIconBrightness: stageBrightness == Brightness.dark
                  ? Brightness.light
                  : Brightness.dark,
            ),
            child: ColoredBox(
              color: stageBackground,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (chromeOpacity > 0)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: Opacity(
                          opacity: chromeOpacity,
                          // Each mode shows its own living scene; choosing a
                          // mode crossfades between them.
                          child: AnimatedSwitcher(
                            duration: reducedMotion
                                ? Duration.zero
                                : const Duration(milliseconds: 420),
                            child: RepaintBoundary(
                              key: ValueKey(backdropMode),
                              child: CustomPaint(
                                size: Size.infinite,
                                painter: ModeMenuBackdrop(
                                  mode: backdropMode,
                                  drift: drift,
                                  scene: menuScene,
                                  reducedMotion: reducedMotion,
                                  stage: backdropStage,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (profile.winterEventActive && chromeOpacity > 0)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: Opacity(
                          opacity: chromeOpacity,
                          child: CustomPaint(
                            key: const ValueKey('winter-menu-snow'),
                            painter: WinterMenuPainter(
                              animation: drift,
                              stage: backdropStage,
                              reducedMotion: reducedMotion,
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (game.infinite)
                    Opacity(
                      opacity: 1 - chromeOpacity,

                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: InfiniteBackdropPainter(
                            game,
                            reducedMotion: MediaQuery.disableAnimationsOf(
                              context,
                            ),
                            repaint: backdrop,
                          ),
                        ),
                      ),
                    ),
                  SafeArea(
                    key: const ValueKey('arcade-stage'),
                    // Side cutouts constrain chrome, not the painted arena.
                    left: false,
                    right: false,
                    top: false,
                    bottom: false,
                    minimum: EdgeInsets.only(
                      top: MediaQuery.paddingOf(context).top * (1 - expansion),
                      bottom:
                          MediaQuery.paddingOf(context).bottom *
                          (1 - expansion),
                    ),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Column(
                          children: [
                            if (headerHeight > .1)
                              SizedBox(
                                height: headerHeight,
                                child: ClipRect(
                                  child: OverflowBox(
                                    alignment: Alignment.topCenter,
                                    minHeight: menuHeaderHeight,
                                    maxHeight: menuHeaderHeight,
                                    child: IgnorePointer(
                                      ignoring: !ready,
                                      child: ExcludeSemantics(
                                        excluding: !ready,
                                        child: Opacity(
                                          opacity: chromeOpacity,
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 20,
                                              vertical: 4,
                                            ),
                                            child: MenuReveal(
                                              animation: reveal,
                                              child: ScaledMenuChrome(
                                                scale: menuScale,
                                                child: SafeArea(
                                                  top: false,
                                                  bottom: false,
                                                  child: menuHeader(),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            Expanded(
                              child: Flex(
                                direction: landscapeMenu
                                    ? Axis.horizontal
                                    : Axis.vertical,
                                children: [
                                  Expanded(
                                    child: Padding(
                                      padding: EdgeInsets.only(
                                        top: menuGap * (1 - expansion),
                                        bottom: menuGap * (1 - expansion),
                                      ),
                                      child: worlds,
                                    ),
                                  ),
                                  SizedBox(
                                    width: landscapeMenu
                                        ? menuFooterWidth * (1 - expansion)
                                        : null,
                                    height: landscapeMenu
                                        ? null
                                        : menuFooterHeight * (1 - expansion),
                                    child: ClipRect(
                                      child: OverflowBox(
                                        minWidth: landscapeMenu
                                            ? menuFooterWidth
                                            : null,
                                        maxWidth: landscapeMenu
                                            ? menuFooterWidth
                                            : null,
                                        minHeight: landscapeMenu
                                            ? null
                                            : menuFooterHeight,
                                        maxHeight: landscapeMenu
                                            ? null
                                            : menuFooterHeight,
                                        alignment: landscapeMenu
                                            ? Alignment.centerRight
                                            : Alignment.bottomCenter,
                                        child: IgnorePointer(
                                          ignoring: !ready,
                                          child: ExcludeSemantics(
                                            excluding: !ready,
                                            child: Opacity(
                                              opacity: chromeOpacity,
                                              child: MenuReveal(
                                                animation: reveal,
                                                child: ScaledMenuChrome(
                                                  scale: menuScale,
                                                  child: menuFooter(),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        if (game.bottomControls)
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom:
                                MediaQuery.paddingOf(context).bottom *
                                    expansion +
                                menuFooterHeight * (1 - expansion),
                            child: SafeArea(
                              top: false,
                              bottom: false,
                              child: bottomInput(controlHeight),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (!returning &&
                      resumeSeconds == 0 &&
                      (game.paused || game.finished))
                    if (game.paused && !briefing && !offeringRevive)
                      Positioned.fill(
                        key: const ValueKey('run-overlay'),
                        child: responsiveRunOverlay(context),
                      )
                    else
                      SafeArea(
                        key: const ValueKey('run-overlay'),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: responsiveRunOverlay(context),
                        ),
                      ),
                  if (resumeSeconds > 0)
                    Positioned.fill(
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          ModalBarrier(
                            color: ink.withAlpha(160),
                            dismissible: false,
                          ),
                          Center(
                            child: Semantics(
                              liveRegion: true,
                              label: 'Resuming in $resumeSeconds',
                              child: Text(
                                '$resumeSeconds',
                                key: const ValueKey('resume-countdown'),
                                style: const TextStyle(
                                  color: cream,
                                  fontSize: 96,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  IgnorePointer(
                    child: RepaintBoundary(
                      key: effectsKey,
                      child: CustomPaint(
                        painter: HeartLossPainter(
                          heartEffects,
                          reducedMotion: MediaQuery.disableAnimationsOf(
                            context,
                          ),
                          repaint: frame,
                        ),
                      ),
                    ),
                  ),
                  if (tutorialOverlay() case final overlay?) overlay,
                ],
              ),
            ),
          );
        },
      ),
    ),
  );
  Widget status() => SizedBox(
    height: 20,
    child: Center(
      child: Text(
        game.message,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: game.phase == GamePhase.sinking && !game.lastSuccess
              ? orange
              : ink.withAlpha(190),
        ),
      ),
    ),
  );

  Widget primary(String text, VoidCallback action, {String? trailing}) =>
      SizedBox(
        width: double.infinity,
        height: 54,
        child: FilledButton(
          onPressed: uiAction(context, action),
          style: FilledButton.styleFrom(
            backgroundColor: menuGold,
            foregroundColor: menuBackground,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 14),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(text, style: label(menuBackground)),
                ),
              ),
              const SizedBox(width: 8),
              trailing != null
                  ? Text(trailing, style: label(menuBackground))
                  : const Icon(Icons.arrow_forward_rounded, size: 20),
            ],
          ),
        ),
      );

  Widget coinDoubleOffer() => Padding(
    padding: const EdgeInsets.only(top: 18),
    child: MenuPanel(
      key: const ValueKey('coin-double-offer'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Double your coins',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: menuGold,
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '${offeringRevive ? 'End this run and watch an ad' : 'Watch an ad'}: '
            '${game.coinsCollected} to ${game.coinsCollected * 2} coins.\n'
            'Your collected coins are already saved.',
            textAlign: TextAlign.center,
            style: TextStyle(color: menuText, fontSize: 12, height: 1.5),
          ),
          if (coinDoubleError != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                coinDoubleError!,
                textAlign: TextAlign.center,
                style: TextStyle(color: menuGold, fontSize: 12),
              ),
            ),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const ValueKey('watch-coin-double-ad'),
            onPressed: uiAction(context, adBusy ? null : watchCoinDoubleAd),
            icon: adBusy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.play_circle_outline),
            label: Text(adBusy ? 'Opening ad…' : 'Watch ad · 2× coins'),
          ),
        ],
      ),
    ),
  );

  Widget reviveOffer() => PopScope(
    canPop: !adBusy,
    child: Container(
      key: const ValueKey('revive-offer'),
      decoration: BoxDecoration(
        color: menuBackground.withAlpha(245),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: menuLine),
      ),
      child: LayoutBuilder(
        builder: (context, bounds) {
          final compact = bounds.maxHeight < 640;
          return Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.all(compact ? 16 : 25),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  RunCoinSummary(
                    key: const ValueKey('revive-coin-summary'),
                    wallet: profile.wallet,
                    collected: game.coinsCollected,
                    unlimited: profile.unlimitedCoins,
                  ),
                  SizedBox(height: compact ? 12 : 28),
                  Icon(
                    Icons.favorite_rounded,
                    color: orange,
                    size: compact ? 36 : 52,
                  ),
                  SizedBox(height: compact ? 8 : 16),
                  Text(
                    'One more chance?',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: cream,
                      fontSize: compact ? 23 : 28,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  SizedBox(height: compact ? 8 : 12),
                  Text(
                    game.merging
                        ? '${formatCompactScore(game.score)} points · Highest ${formatMergeNumber(game.mergeRun.highest)}'
                        : '${game.score} points · ${game.metres}m',
                    style: label(brass),
                  ),
                  SizedBox(height: compact ? 10 : 16),
                  Text(
                    game.merging
                        ? 'Watch an ad to continue with the same snake.\nOne continue per run.'
                        : 'Watch an ad to continue with 1 heart.\nOne revive per run.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: cream, height: 1.5),
                  ),
                  if (reviveError != null)
                    Padding(
                      padding: EdgeInsets.only(top: compact ? 8 : 16),
                      child: Text(
                        reviveError!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: brass, fontSize: 12),
                      ),
                    ),
                  SizedBox(height: compact ? 14 : 24),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      key: const ValueKey('watch-revive-ad'),
                      onPressed: uiAction(
                        context,
                        adBusy ? null : watchReviveAd,
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: brass,
                        foregroundColor: ink,
                        disabledBackgroundColor: brass.withAlpha(120),
                        disabledForegroundColor: cream,
                        padding: EdgeInsets.symmetric(
                          vertical: compact ? 12 : 15,
                          horizontal: 12,
                        ),
                      ),
                      icon: adBusy
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: cream,
                              ),
                            )
                          : const Icon(Icons.play_circle_outline),
                      label: Text(
                        adBusy
                            ? 'Opening ad…'
                            : game.merging
                            ? 'Watch ad · Continue'
                            : 'Watch ad · +1 heart',
                      ),
                    ),
                  ),
                  SizedBox(height: compact ? 4 : 10),
                  TextButton(
                    key: const ValueKey('decline-revive'),
                    onPressed: uiAction(context, adBusy ? null : declineRevive),
                    child: const Text(
                      'No thanks · End run',
                      style: TextStyle(color: cream),
                    ),
                  ),
                  if (offeringCoinDouble) coinDoubleOffer(),
                ],
              ),
            ),
          );
        },
      ),
    ),
  );

  Widget responsiveRunOverlay(BuildContext context) {
    final scale = wideMenuScale(MediaQuery.sizeOf(context));
    final overlay = boardOverlay();
    if (scale == 1) return overlay;
    if (game.paused && !briefing) {
      return ScaledMenuChrome(scale: scale, child: overlay);
    }
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 520 * scale),
        child: ScaledMenuChrome(scale: scale, child: overlay),
      ),
    );
  }

  Widget boardOverlay() => offeringRevive
      ? reviveOffer()
      : game.winterChallenge && game.finished
      ? WinterChallengeResult(
          won: game.won,
          profile: profile,
          onHome: home,
          onRetry: profile.winterEventActive
              ? () => start(GameMode.classic, winterChallenge: true)
              : null,
          onEquip: profile.selectedPlatform == PlatformStyle.candyCane
              ? null
              : () => setState(
                  () => profile.selectPlatform(PlatformStyle.candyCane),
                ),
        )
      : game.merging && game.finished
      ? PopScope(
          canPop: !adBusy,
          child: MergeResult(
            run: game.mergeRun,
            coinsEarned: game.coinsCollected,
            coinsDoubled: profile.infiniteCoinsDoubled(game),
            coinDoubleOffer: offeringCoinDouble ? coinDoubleOffer() : null,
            newBest: newBest,
            onRetry: adBusy ? null : () => start(GameMode.merge2048),
            onHome: adBusy ? null : home,
          ),
        )
      : briefing
      ? FinaleBriefing(
          game: game,
          onPlay: pause,
          onBack: () async {
            setState(() => briefing = false);
            await home();
            if (mounted) unawaited(selectLevel());
          },
        )
      : PopScope(
          canPop: !adBusy,
          child: Container(
            key: game.paused ? const ValueKey('pause-panel') : null,
            decoration: BoxDecoration(
              color: game.paused
                  ? const Color(0xB3121419)
                  : menuBackground.withAlpha(245),
              borderRadius: game.paused
                  ? BorderRadius.zero
                  : BorderRadius.circular(28),
            ),
            child: Stack(
              children: [
                if (celebrateLevel)
                  const Positioned.fill(child: LevelFireworks()),
                Center(
                  child: Padding(
                    padding:
                        const EdgeInsets.all(25) +
                        (game.paused
                            ? MediaQuery.paddingOf(context)
                            : EdgeInsets.zero),
                    child: LayoutBuilder(
                      builder: (context, bounds) {
                        final details = <Widget>[
                          Icon(
                            game.paused
                                ? Icons.pause_circle_outline
                                : game.won
                                ? Icons.workspace_premium_outlined
                                : Icons.refresh_rounded,
                            size: 48,
                            color: game.paused ? Colors.white : menuGold,
                          ),
                          const SizedBox(height: 14),
                          Text(
                            game.paused
                                ? 'Paused'
                                : game.won
                                ? (game.merging
                                      ? 'A brilliant chain.'
                                      : 'Pure precision.')
                                : 'So close.\nGo again.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 30,
                              color: cream,
                              fontWeight: FontWeight.w800,
                              height: 1.1,
                              letterSpacing: -1,
                            ),
                          ),
                          if (game.finished) ...[
                            const SizedBox(height: 12),
                            Text(
                              game.mode == GameMode.classic
                                  ? game.won
                                        ? 'LEVEL COMPLETE'
                                        : 'TRY AGAIN'
                                  : newBest
                                  ? 'NEW PERSONAL BEST'
                                  : game.practice
                                  ? 'PRACTICE COMPLETE'
                                  : game.infinite
                                  ? 'INFINITE RUN COMPLETE'
                                  : 'RUN COMPLETE',
                              style: label(brass),
                            ),
                            const SizedBox(height: 8),
                            if (game.mode != GameMode.classic)
                              Text(
                                formatCompactScore(game.score),
                                style: TextStyle(
                                  fontSize: scoreFontSize(
                                    42,
                                    formatCompactScore(game.score),
                                  ),
                                  fontFamily: 'monospace',
                                  color: cream,
                                ),
                              ),
                            Text(
                              !game.won || game.merging
                                  ? (game.infinite
                                        ? '${game.metres}m · Best combo x${game.survival.bestCombo}\n${game.message}  ${game.coinsCollected * (profile.infiniteCoinsDoubled(game) ? 2 : 1)} coins saved.'
                                        : game.message)
                                  : '${game.completed}/10 holes  •  ${game.bestStreak} best streak',
                              style: TextStyle(fontSize: 12, color: menuMuted),
                            ),
                            if (game.mode == GameMode.classic && game.won)
                              Padding(
                                padding: const EdgeInsets.only(top: 16),
                                child: Text(
                                  profile.earnedLevelCoinPrize(game)
                                      ? '+${game.coinsCollected} coins for new stars'
                                      : 'Level complete · No new star reward',
                                  key: const ValueKey('level-coin-prize'),
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: menuGold,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            if (offeringCoinDouble) coinDoubleOffer(),
                            if (profile.infiniteCoinsDoubled(game))
                              Padding(
                                padding: const EdgeInsets.only(top: 16),
                                child: Text(
                                  'Coins doubled! +${game.coinsCollected} bonus coins saved.',
                                  key: const ValueKey('coins-doubled'),
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: menuGold,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            if (profile.achievementsReady > 0)
                              TextButton.icon(
                                onPressed: uiAction(
                                  context,
                                  adBusy ? null : showAchievements,
                                ),
                                style: TextButton.styleFrom(
                                  foregroundColor: brass,
                                ),
                                icon: const Icon(Icons.emoji_events_outlined),
                                label: Text(
                                  '${profile.achievementsReady} achievement rewards ready',
                                ),
                              ),
                            if (!game.infinite &&
                                !game.practice &&
                                !game.merging)
                              MasteryResult(
                                game: game,
                                onStarRevealed: game.mode == GameMode.classic
                                    ? (_) => unawaited(
                                        feedback.playStarReveal(profile),
                                      )
                                    : null,
                                record: game.daily
                                    ? profile.dailyRecord(
                                        game.dailyKey,
                                        game.controlMode,
                                      )
                                    : profile.levelRecord(
                                        game.level,
                                        game.controlMode,
                                      ),
                                unlocks: const [],
                              ),
                          ],
                          if (game.paused) ...[
                            const SizedBox(height: 20),
                            pauseAudioControls(),
                          ],
                        ];
                        final actions = <Widget>[
                          const SizedBox(height: 22),
                          SizedBox(
                            width: double.infinity,
                            height: 60,
                            child: FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: menuGold,
                                foregroundColor: menuBackground,
                              ),
                              onPressed: uiAction(
                                context,
                                adBusy
                                    ? null
                                    : game.paused
                                    ? pause
                                    : () {
                                        if (game.won &&
                                            game.mode == GameMode.classic &&
                                            game.level < ClassicLevels.count) {
                                          if (!profile.selectClassicLevel(
                                            game.level + 1,
                                          )) {
                                            unawaited(selectLevel());
                                            return;
                                          }
                                          unawaited(profile.save());
                                        }
                                        start(
                                          game.mode,
                                          challengeDate: game.dailyDate,
                                          winterChallenge: game.winterChallenge,
                                        );
                                      },
                                cue: game.paused && _usesResumeCountdown
                                    ? null
                                    : UiCue.tap,
                              ),
                              child: Text(
                                game.paused
                                    ? 'RESUME RUN'
                                    : game.won &&
                                          game.mode == GameMode.classic &&
                                          game.level < ClassicLevels.count
                                    ? profile.isClassicLevelUnlocked(
                                            game.level + 1,
                                          )
                                          ? 'NEXT LEVEL'
                                          : 'EARN MORE STARS'
                                    : 'ONE MORE RUN',
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                          if (game.won &&
                              game.mode == GameMode.classic &&
                              game.level < ClassicLevels.count &&
                              !profile.isClassicLevelUnlocked(game.level + 1))
                            Padding(
                              padding: const EdgeInsets.only(top: 10),
                              child: Text(
                                'Level ${game.level + 1} needs ${ClassicLevels.requiredStars(game.level + 1)} stars · You have ${profile.totalStars}',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: cream,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          if (game.finished &&
                              game.won &&
                              game.mode == GameMode.classic)
                            pauseAction(
                              'LEVELS',
                              Icons.route_rounded,
                              selectLevel,
                            ),
                          if (game.won && !game.practice)
                            pauseAction(
                              'RETRY THIS BOARD',
                              Icons.refresh_rounded,
                              () {
                                // The win already moved progress to the next level.
                                if (game.mode == GameMode.classic) {
                                  profile.selectClassicLevel(game.level);
                                }
                                start(
                                  game.mode,
                                  challengeDate: game.dailyDate,
                                  winterChallenge: game.winterChallenge,
                                );
                              },
                            ),
                          // A paused run can be dropped for a fresh one in any mode.
                          if (game.paused &&
                              (!game.winterChallenge ||
                                  profile.winterEventActive))
                            pauseAction(
                              'RESTART RUN',
                              Icons.restart_alt_rounded,
                              () => start(
                                game.mode,
                                challengeDate: game.dailyDate,
                                winterChallenge: game.winterChallenge,
                              ),
                            ),
                          if (tutorialActive &&
                              !profile.tutorial.gameplayComplete)
                            TextButton(
                              onPressed: uiAction(context, skipTutorial),
                              child: const Text('Skip Tutorial'),
                            ),
                          pauseAction(
                            'BACK TO MENU',
                            Icons.home_outlined,
                            home,
                          ),
                        ];
                        final tutorialResult =
                            game.finished &&
                            tutorialActive &&
                            tutorialStep == TutorialStep.dailyChallenge &&
                            game.mode == GameMode.classic &&
                            game.level == 1;
                        if (tutorialResult && bounds.maxHeight >= 400) {
                          return Column(
                            children: [
                              Expanded(
                                child: SingleChildScrollView(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: details,
                                  ),
                                ),
                              ),
                              ...actions,
                            ],
                          );
                        }
                        return SingleChildScrollView(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [...details, ...actions],
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        );

  Widget pauseAudioControls() => Center(
    child: Container(
      constraints: const BoxConstraints(maxWidth: 460),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xF02C3038),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0x45FFFFFF)),
      ),
      child: Column(children: [pauseVolumeRow(true), pauseVolumeRow(false)]),
    ),
  );

  Widget pauseVolumeRow(bool music) {
    final name = music ? 'music' : 'sound';
    final level = music
        ? profile.effectiveMusicVolume
        : profile.effectiveSoundVolume;
    void change(double value, {bool save = false}) {
      setState(
        () => profile.setAudioLevel(forMusic: music, value: value / 100),
      );
      syncMusic();
      if (save) unawaited(profile.save());
    }

    return Row(
      children: [
        IconButton(
          key: ValueKey('pause-$name-mute'),
          tooltip: '${level > 0 ? 'Mute' : 'Unmute'} $name',
          color: level > 0 ? Colors.white : const Color(0xFF92969E),
          onPressed: uiAction(context, () {
            setState(() => profile.toggleAudioMute(forMusic: music));
            syncMusic();
            unawaited(profile.save());
          }),
          icon: Icon(
            music
                ? (level > 0
                      ? Icons.music_note_rounded
                      : Icons.music_off_rounded)
                : (level > 0
                      ? Icons.volume_up_rounded
                      : Icons.volume_off_rounded),
          ),
        ),
        SizedBox(
          width: 49,
          child: Text(
            music ? 'Music' : 'Sound',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        Expanded(
          child: Slider(
            key: ValueKey('pause-$name-slider'),
            value: (level * 100).clamp(0.0, 100.0),
            min: 0,
            max: 100,
            divisions: 100,
            activeColor: menuGold,
            inactiveColor: const Color(0x33FFFFFF),
            label: '${(level * 100).round()}%',
            semanticFormatterCallback: (value) =>
                '${value.round()} percent $name volume',
            onChanged: (value) => change(value),
            onChangeEnd: (value) => change(value, save: true),
          ),
        ),
        SizedBox(
          width: 32,
          child: Text(
            '${(level * 100).round()}',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontSize: 12),
          ),
        ),
      ],
    );
  }

  /// The Options counterpart of [pauseVolumeRow], sharing the same levels.
  Widget settingsVolume(
    StateSetter update, {
    required bool music,
    required String title,
    required String subtitle,
  }) {
    void change(double value, {bool save = false}) {
      update(() => profile.setAudioLevel(forMusic: music, value: value));
      syncMusic();
      if (save) unawaited(profile.save());
    }

    return MenuVolumeSlider(
      name: music ? 'music' : 'sound',
      title: title,
      subtitle: subtitle,
      icon: music ? Icons.music_note_rounded : Icons.graphic_eq_rounded,
      mutedIcon: music ? Icons.music_off_rounded : Icons.volume_off_rounded,
      level: music
          ? profile.effectiveMusicVolume
          : profile.effectiveSoundVolume,
      onChanged: change,
      onChangeEnd: (value) => change(value, save: true),
      onToggleMute: () {
        update(() => profile.toggleAudioMute(forMusic: music));
        syncMusic();
        unawaited(profile.save());
      },
    );
  }

  Widget pauseAction(String text, IconData icon, VoidCallback onPressed) =>
      Padding(
        padding: const EdgeInsets.only(top: 12),
        child: SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 58),
              backgroundColor: game.paused
                  ? (icon == Icons.restart_alt_rounded
                        ? menuGold
                        : const Color(0xD9434751))
                  : menuHighlight,
              foregroundColor: game.paused && icon == Icons.restart_alt_rounded
                  ? menuOnAccent
                  : menuText,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              textStyle: const TextStyle(
                fontFamily: 'sans-serif',
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            onPressed: uiAction(context, adBusy ? null : onPressed),
            icon: Icon(icon, size: 23),
            label: Text(text, textAlign: TextAlign.center),
          ),
        ),
      );

  Future<void> showClub() => trackScreen('club', _showClub);

  Future<void> _showClub() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ClubScreen(
          profile: profile,
          cloudProgress: widget.cloudProgress,
          // The playtest recorder is a study tool, not a player feature.
          recorder: kReleaseMode ? null : playtest,
          onPlay: (mode, level, date) {
            if (mode == GameMode.classic) profile.classicLevel = level;
            unawaited(profile.save());
            start(mode, challengeDate: date);
          },
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> showSettings() => trackScreen('settings', _showSettingsSheet);

  Future<void> _showSettingsSheet() => showModalBottomSheet<void>(
    context: context,
    backgroundColor: menuBackground,
    showDragHandle: false,
    enableDrag: false,
    isScrollControlled: true,
    useSafeArea: true,
    constraints: BoxConstraints(
      maxHeight: MediaQuery.sizeOf(context).height * .9,
    ),
    builder: (context) => StatefulBuilder(
      builder: (context, update) => MenuSurface(
        child: SettingsSheet(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 0, 22, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                MenuAction(
                  key: const ValueKey('replay-tutorial'),
                  title: 'Replay Tutorial',
                  subtitle: 'A quick refresher on the essentials',
                  icon: Icons.school_outlined,
                  onTap: () {
                    Navigator.pop(context);
                    replayTutorial();
                  },
                ),
                const SizedBox(height: 14),
                MenuAction(
                  key: const ValueKey('privacy-policy'),
                  title: 'Privacy Policy',
                  subtitle: 'How Rollrise handles your data',
                  icon: Icons.privacy_tip_outlined,
                  onTap: () => Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) => PrivacyPolicyPage(analytics: analytics),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                if (widget.adConsent != null)
                  ListenableBuilder(
                    listenable: widget.adConsent!,
                    builder: (context, _) =>
                        widget.adConsent!.privacyOptionsRequired
                        ? Padding(
                            padding: const EdgeInsets.only(bottom: 14),
                            child: MenuAction(
                              key: const ValueKey('ad-privacy-options'),
                              title: 'Ad privacy choices',
                              subtitle:
                                  'Review or change your advertising choices',
                              icon: Icons.manage_accounts_outlined,
                              onTap: () async {
                                final error = await widget.adConsent!
                                    .showPrivacyOptions();
                                if (context.mounted && error != null) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text(error)),
                                  );
                                }
                              },
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                const MenuSection('Choose your controls'),
                const SizedBox(height: 12),
                ControlOptions(
                  value: profile.preferredControlMode,
                  haloJoystick: profile.haloJoystick,
                  onHaloChanged: (halo) {
                    profile.haloJoystick = halo;
                    game.haloJoystick = halo;
                  },
                  onChanged: (mode) {
                    update(() => profile.controlMode = mode);
                    setState(() {
                      game.setControlMode(controlForMode(game.mode));
                    });
                    unawaited(profile.save());
                  },
                ),
                const SizedBox(height: 26),
                const MenuSection('Feel & sound'),
                const SizedBox(height: 12),
                settingsVolume(
                  update,
                  music: false,
                  title: 'Sound Effects',
                  subtitle: 'Shots, lasers, rewards, and game cues',
                ),
                if (InfiniteMusic.bundled)
                  settingsVolume(
                    update,
                    music: true,
                    title: 'Music',
                    subtitle: 'Level and adaptive Infinite soundtracks',
                  ),
                MenuToggle(
                  title: 'Haptic feedback',
                  icon: Icons.vibration_rounded,
                  subtitle: 'Feel targets and impacts',
                  value: profile.haptics,
                  onChanged: (v) {
                    update(() => profile.haptics = v);
                    unawaited(profile.save());
                  },
                ),
                if (!profile.available) ...[
                  const SizedBox(height: 16),
                  Text(
                    'Local storage is unavailable. Records will last for this session.',
                    style: TextStyle(color: menuMuted),
                  ),
                ],
                const SizedBox(height: 18),
                MenuAction(
                  title: 'Goals, friends & backup',
                  icon: Icons.emoji_events_outlined,
                  onTap: () {
                    Navigator.pop(context);
                    showClub();
                  },
                ),
                const SizedBox(height: 8),
                Text(
                  'Rollrise / No rush. Just precision.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11, color: menuMuted),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
