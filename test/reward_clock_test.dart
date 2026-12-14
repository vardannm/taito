import 'dart:async';
import 'package:balance_arcade/profile.dart';
import 'package:balance_arcade/reward_clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  setUp(
    () => SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty(),
  );

  test('reads fresh HTTPS server date', () async {
    final client = MockClient((request) async {
      expect(request.url.scheme, 'https');
      expect(request.url.queryParameters['rollrise'], isNotEmpty);
      expect(request.headers['Cache-Control'], contains('no-cache'));
      return http.Response(
        '',
        204,
        headers: {'date': 'Sat, 12 Dec 2026 12:00:00 GMT'},
      );
    });
    addTearDown(client.close);
    expect(
      await fetchRewardTime(client: client),
      DateTime.utc(2026, 12, 12, 12),
    );
  });

  for (final response in [
    http.Response('', 204),
    http.Response('', 204, headers: {'date': 'invalid'}),
    http.Response('', 200, headers: {'date': 'Sat, 12 Dec 2026 12:00:00 GMT'}),
    http.Response(
      '',
      204,
      headers: {'date': 'Sat, 12 Dec 2026 12:00:00 GMT', 'age': '60'},
    ),
  ]) {
    test(
      'rejects missing, invalid, unsuccessful or stale response ${response.headers}',
      () async {
        final client = MockClient((_) async => response);
        addTearDown(client.close);
        await expectLater(
          fetchRewardTime(client: client),
          throwsFormatException,
        );
      },
    );
  }

  test(
    'claims follow server days across restart and never device days',
    () async {
      var serverDay = DateTime.utc(2026, 12, 12);
      final first = PlayerProfile(rewardTime: () async => serverDay);
      expect(await first.claimDailyPrize(), '10 coins');
      final restarted = PlayerProfile(rewardTime: () async => serverDay);
      await restarted.load();
      expect(await restarted.claimDailyPrize(), isNull);
      expect(restarted.wallet, 10);
      serverDay = serverDay.add(const Duration(days: 1));
      expect(await restarted.claimDailyPrize(), '15 coins');
      expect(restarted.wallet, 25);
      expect(restarted.dailyPrizes.lastClaim, serverDay);
    },
  );

  test(
    'network failure never awards a prize or falls back to local time',
    () async {
      var online = true;
      final profile = PlayerProfile(
        rewardTime: () async {
          if (!online) throw Exception('offline');
          return DateTime.utc(2026, 12, 12);
        },
      );
      await profile.refreshRewardTime();
      online = false;
      expect(await profile.claimDailyPrize(), isNull);
      expect(profile.rewardTimeUnavailable, isTrue);
      expect(profile.wallet, 0);
      expect(profile.dailyPrizes.claimed, 0);
      online = true;
      expect(await profile.claimDailyPrize(), '10 coins');
      expect(profile.rewardTimeUnavailable, isFalse);
    },
  );

  test(
    'legacy future claim dates recover without an extra prize today',
    () async {
      final today = DateTime.utc(2026, 12, 12);
      final profile = PlayerProfile(rewardTime: () async => today);
      profile.dailyPrizes.claimed = 3;
      profile.dailyPrizes.lastClaim = DateTime.utc(2030);
      expect(await profile.claimDailyPrize(), isNull);
      expect(profile.dailyPrizes.lastClaim, today);
      expect(profile.dailyPrizes.claimed, 3);
      expect(profile.wallet, 0);
      final restored = PlayerProfile();
      await restored.load();
      expect(restored.dailyPrizes.lastClaim, today);
    },
  );

  test('concurrent taps during date verification award only once', () async {
    final clock = Completer<DateTime>();
    final profile = PlayerProfile(rewardTime: () => clock.future);
    final first = profile.claimDailyPrize();
    expect(await profile.claimDailyPrize(), isNull);
    clock.complete(DateTime.utc(2026, 12, 12));
    expect(await first, '10 coins');
    expect(profile.wallet, 10);
    expect(profile.dailyPrizes.claimed, 1);
  });
}
