import 'package:balance_arcade/achievements.dart';
import 'package:balance_arcade/ball_cosmetics.dart';
import 'package:balance_arcade/daily_prize_sheet.dart';
import 'package:balance_arcade/daily_prizes.dart';
import 'package:balance_arcade/profile.dart';
import 'package:balance_arcade/progress_backup.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  test(
    'a missed UTC calendar day resets even when fewer than 48 hours passed',
    () async {
      final profile = PlayerProfile();
      final first = DateTime.utc(2026, 12, 12, 23, 59);
      expect(await profile.claimDailyPrize(now: first), '10 coins');
      expect(
        await profile.claimDailyPrize(now: DateTime.utc(2026, 12, 14)),
        '10 coins',
      );
      expect(profile.dailyPrizes.streak, 1);
      expect(profile.dailyPrizes.claimed, 2);
      expect(profile.wallet, 20);
      expect(
        await profile.claimDailyPrize(now: DateTime.utc(2026, 12, 14, 23, 59)),
        isNull,
      );
      expect(profile.wallet, 20);
    },
  );

  for (final first in [
    DateTime.utc(2026, 12, 12, 23, 59),
    DateTime.utc(2026, 12, 31, 23, 59),
  ]) {
    test('the next UTC day continues across midnight from $first', () async {
      final profile = PlayerProfile();
      await profile.claimDailyPrize(now: first);
      expect(
        await profile.claimDailyPrize(
          now: first.add(const Duration(minutes: 1)),
        ),
        '15 coins',
      );
      expect(profile.dailyPrizes.streak, 2);
      expect(profile.wallet, 25);
    });
  }

  test(
    'verified return resets before claiming and persists without losing gear or lifetime achievements',
    () async {
      var now = DateTime.utc(2026, 12, 1);
      final profile = PlayerProfile(rewardTime: () async => now);
      for (var day = 1; day <= 6; day++) {
        now = DateTime.utc(2026, 12, day);
        await profile.claimDailyPrize();
      }
      expect(profile.dailyPrizes.streak, 6);
      expect(profile.wallet, 80);
      expect(profile.ownedBalls, contains(BallCosmetic.coral));
      now = DateTime.utc(2026, 12, 8);
      final restarted = PlayerProfile(rewardTime: () async => now);
      await restarted.load();
      await restarted.refreshRewardTime();
      expect(restarted.dailyPrizes.streak, 0);
      expect(restarted.dailyPrizes.nextDay, 1);
      expect(restarted.dailyPrizes.claimed, 6);
      expect(restarted.wallet, 80);
      expect(restarted.ownedBalls, contains(BallCosmetic.coral));
      expect(restarted.achievementEarned(Achievement.visits3), isTrue);
      final saved = PlayerProfile();
      await saved.load();
      expect(saved.dailyPrizes.streak, 0);
      expect(saved.dailyPrizes.lastVisit, now);
      expect(await restarted.claimDailyPrize(), '10 coins');
      expect(restarted.dailyPrizes.streak, 1);
      expect(restarted.dailyPrizes.claimed, 7);
      expect(restarted.achievementEarned(Achievement.visits7), isTrue);
      expect(restarted.wallet, 90);
    },
  );

  test('daily game visits preserve reward progress without a claim', () async {
    var now = DateTime.utc(2026, 12, 1);
    final profile = PlayerProfile(rewardTime: () async => now);
    for (var day = 1; day <= 3; day++) {
      now = DateTime.utc(2026, 12, day);
      await profile.claimDailyPrize();
    }
    for (var day = 4; day <= 5; day++) {
      now = DateTime.utc(2026, 12, day);
      await profile.refreshRewardTime();
      await profile.refreshRewardTime();
      expect(profile.dailyPrizes.streak, 3);
      expect(profile.dailyPrizes.claimed, 3);
    }
    final restarted = PlayerProfile(rewardTime: () async => now);
    await restarted.load();
    expect(restarted.dailyPrizes.lastVisit, DateTime.utc(2026, 12, 5));
    now = DateTime.utc(2026, 12, 6);
    expect(await restarted.claimDailyPrize(), '25 coins');
    expect(restarted.dailyPrizes.streak, 4);
    now = DateTime.utc(2026, 12, 8); // No visit on December 7.
    await restarted.refreshRewardTime();
    expect(restarted.dailyPrizes.streak, 0);
    expect(await restarted.claimDailyPrize(), '10 coins');
    expect(restarted.dailyPrizes.claimed, 5);
    expect(restarted.ownedBalls, equals({BallCosmetic.steel}));
  });

  test(
    'gear eligibility restarts after a missed day and needs a fresh reward cycle',
    () async {
      final profile = PlayerProfile();
      for (var day = 1; day <= 4; day++) {
        await profile.claimDailyPrize(now: DateTime.utc(2026, 12, day));
      }
      expect(
        await profile.claimDailyPrize(now: DateTime.utc(2026, 12, 6)),
        '10 coins',
      );
      expect(profile.dailyPrizes.claimed, 5);
      expect(profile.dailyPrizes.streak, 1);
      expect(profile.ownedBalls, equals({BallCosmetic.steel}));
      for (var day = 7; day <= 10; day++) {
        await profile.claimDailyPrize(now: DateTime.utc(2026, 12, day));
      }
      expect(profile.dailyPrizes.streak, 5);
      expect(profile.dailyPrizes.claimed, 9);
      expect(profile.ownedBalls, contains(BallCosmetic.coral));
      expect(profile.wallet, 140);
    },
  );

  test(
    'backup keeps streak, lifetime claims and visit dates independent',
    () async {
      final profile = PlayerProfile();
      profile.dailyPrizes
        ..claimed = 12
        ..streak = 2
        ..lastClaim = DateTime.utc(2026, 12, 9)
        ..lastVisit = DateTime.utc(2026, 12, 10);
      await profile.saveEconomy();
      final restored = PlayerProfile();
      await restored.load();
      expect(restored.dailyPrizes.streak, 2);
      expect(restored.dailyPrizes.claimed, 12);
      final decoded = ProgressBackup.decode(
        ProgressBackup.encode(restored),
        testEconomy: false,
      );
      final target = PlayerProfile();
      await ProgressBackup.restore(target, decoded);
      expect(target.dailyPrizes.lastVisit, DateTime.utc(2026, 12, 10));
      expect(
        await target.claimDailyPrize(now: DateTime.utc(2026, 12, 11)),
        '20 coins',
      );
      expect(target.dailyPrizes.streak, 3);
      expect(target.dailyPrizes.claimed, 13);
      expect(
        await target.claimDailyPrize(now: DateTime.utc(2026, 12, 13)),
        '10 coins',
      );
      expect(target.dailyPrizes.streak, 1);
    },
  );

  test('old saves preserve the current reward day but expire after a gap', () {
    final old = DailyPrizes.fromJson({'claimed': 4, 'lastClaim': '2026-12-12'});
    expect(old.streak, 4);
    expect(old.nextDayAt(DateTime.utc(2026, 12, 13)), 5);
    expect(old.nextDayAt(DateTime.utc(2026, 12, 14)), 1);
    expect(old.recordVisit(DateTime.utc(2026, 12, 14)), isTrue);
    expect(old.streak, 0);
    expect(old.claimed, 4);
    final reloaded = DailyPrizes.fromJson(old.toJson());
    expect(reloaded.streak, 0);
    expect(reloaded.claimed, 4);
    expect(reloaded.lastVisit, DateTime.utc(2026, 12, 14));
  });

  test(
    'offline verification cannot reset or advance a streak using device time',
    () async {
      final profile = PlayerProfile(
        rewardTime: () async => throw Exception('offline'),
      );
      profile.dailyPrizes
        ..claimed = 4
        ..streak = 4
        ..lastClaim = DateTime.utc(2026, 1, 1)
        ..lastVisit = DateTime.utc(2026, 1, 1);
      expect(await profile.refreshRewardTime(), isNull);
      expect(await profile.claimDailyPrize(), isNull);
      expect(profile.dailyPrizes.streak, 4);
      expect(profile.dailyPrizes.claimed, 4);
      expect(profile.dailyPrizes.lastVisit, DateTime.utc(2026, 1, 1));
    },
  );

  for (final gap in [1, 2]) {
    test(
      'restoring a $gap-day-old save preserves today and expires a missed visit',
      () async {
        var now = DateTime.utc(2026, 12, 14);
        final target = PlayerProfile(rewardTime: () async => now);
        await target.refreshRewardTime();
        final source = PlayerProfile();
        source.dailyPrizes
          ..claimed = 3
          ..streak = 3
          ..lastClaim = now.subtract(Duration(days: gap))
          ..lastVisit = now.subtract(Duration(days: gap));
        await ProgressBackup.restore(target, source);
        expect(target.dailyPrizes.lastVisit, now);
        expect(target.dailyPrizes.streak, gap == 1 ? 3 : 0);
        expect(target.dailyPrizes.claimed, 3);
        now = now.add(const Duration(days: 1));
        await target.refreshRewardTime();
        expect(target.dailyPrizes.streak, gap == 1 ? 3 : 0);
        expect(
          await target.claimDailyPrize(),
          gap == 1 ? '25 coins' : '10 coins',
        );
      },
    );
  }

  testWidgets(
    'the reward sheet shows Day 1 after a missed visit and updates to claimed',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final profile = PlayerProfile(
        rewardTime: () async => DateTime.utc(2026, 12, 14),
      );
      profile.dailyPrizes
        ..claimed = 9
        ..streak = 9
        ..lastClaim = DateTime.utc(2026, 12, 12)
        ..lastVisit = DateTime.utc(2026, 12, 12);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: DailyPrizeSheet(profile: profile)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Day 1'), findsOneWidget);
      expect(find.text('Day 10'), findsNothing);
      expect(
        find.textContaining('Miss a day and restart at Day 1'),
        findsOneWidget,
      );
      final claim = find.text('CLAIM 10 COINS');
      await tester.ensureVisible(claim);
      await tester.tap(claim);
      await tester.pumpAndSettle();
      expect(find.text('CLAIMED TODAY'), findsOneWidget);
      expect(profile.dailyPrizes.streak, 1);
      expect(profile.dailyPrizes.claimed, 10);
      expect(profile.wallet, 10);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
