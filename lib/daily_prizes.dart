import 'rewards.dart';

/// One claim per UTC day. Reward progress requires consecutive visits; lifetime claims
/// remain separate so a broken streak does not erase visit achievements.
class DailyPrizes {
  int claimed = 0;
  DateTime? lastClaim, lastVisit;
  int? _streak;
  static const coins = [10, 15, 20, 25];
  static const rewardInterval = 5;

  // Existing saves only stored lifetime claims. Preserve their current day
  // until a verified date establishes whether the streak is still active.
  int get streak => _streak ?? claimed;
  set streak(int value) => _streak = value;
  int get nextDay => streak + 1;

  bool missedDay(DateTime now) {
    final previous = lastVisit ?? lastClaim;
    return previous != null &&
        DailyChallenge.day(
              now,
            ).difference(DailyChallenge.day(previous)).inDays >
            1;
  }

  /// Opening or resuming the game counts as a visit, even without a claim.
  bool recordVisit(DateTime now) {
    final reset = resetIfMissed(now);
    final today = DailyChallenge.day(now);
    if (lastVisit == null || today.isAfter(DailyChallenge.day(lastVisit!))) {
      lastVisit = today;
      return true;
    }
    return reset;
  }

  int streakAt(DateTime now) => missedDay(now) ? 0 : streak;
  int nextDayAt(DateTime now) => streakAt(now) + 1;

  /// Called with verified server time, never the editable device clock.
  bool resetIfMissed(DateTime now) {
    if (!missedDay(now) || streak == 0) return false;
    _streak = 0;
    return true;
  }

  static bool isGearDay(int day) => day % rewardInterval == 0;

  /// Gear days grant these coins when the eligible collection is complete.
  static int coinReward(int day) =>
      isGearDay(day) ? 100 : coins[(day - 1) % rewardInterval];
  bool canClaim(DateTime now) =>
      lastClaim == null ||
      DailyChallenge.day(now).isAfter(DailyChallenge.day(lastClaim!));
  int displayedDay(DateTime now) =>
      canClaim(now) ? nextDayAt(now) : streakAt(now).clamp(1, 1 << 30);

  int firstDisplayedDay(DateTime now) =>
      (displayedDay(now) - 1) ~/ rewardInterval * rewardInterval + 1;

  Map<String, Object?> toJson() => {
    'claimed': claimed,
    'streak': streak,
    'lastClaim': lastClaim == null ? null : DailyChallenge.key(lastClaim!),
    'lastVisit': lastVisit == null ? null : DailyChallenge.key(lastVisit!),
  };

  static DailyPrizes fromJson(dynamic data) {
    final result = DailyPrizes();
    if (data is! Map<String, dynamic>) return result;
    final visitRaw = data['lastVisit'];
    final visitDate = visitRaw is String
        ? DateTime.tryParse('${visitRaw}T00:00:00Z')
        : null;
    if (visitDate != null && DailyChallenge.key(visitDate) == visitRaw) {
      result.lastVisit = visitDate;
    }
    final count = data['claimed'];
    final raw = data['lastClaim'];
    final date = raw is String ? DateTime.tryParse('${raw}T00:00:00Z') : null;
    if (count is int &&
        count > 0 &&
        count <= 1 << 30 &&
        date != null &&
        DailyChallenge.key(date) == raw) {
      result.claimed = count;
      result.lastClaim = date;
      final streak = data['streak'];
      if (data.containsKey('streak')) {
        result.streak = streak is int && streak >= 0 && streak <= count
            ? streak
            : 0;
      }
    }
    return result;
  }
}
