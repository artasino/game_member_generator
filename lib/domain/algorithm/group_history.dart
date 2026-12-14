/// 集合の重なりを、並び順やチーム分けに依存せずに評価する。
abstract final class GroupHistory {
  /// 累計の1回分とは別に、直前に2、2回前に1を加算する。
  static int recentBonus(int roundsAgo) => switch (roundsAgo) {
        1 => 2,
        2 => 1,
        _ => 0,
      };

  static String key(Iterable<String> ids) =>
      (ids.toList()..sort()).map((id) => '${id.length}:$id').join();

  /// 過去にも同じグループにいた2人組の数。人数上避けられない分を除く。
  static int repeatedPairs(Set<String> ids, Set<String> previous,
      {int? population}) {
    final common = ids.where(previous.contains).length;
    final unavoidable =
        population == null ? 0 : ids.length + previous.length - population;
    return _pairs(common) - _pairs(unavoidable);
  }

  static int overlap(
      Set<String> ids, List<Set<String>> newestFirst, int population) {
    var score = 0;
    for (final (offset, prior) in newestFirst.indexed) {
      score += repeatedPairs(ids, prior, population: population) *
          (1 + recentBonus(offset + 1));
    }
    return score;
  }

  static int _pairs(int count) => count < 2 ? 0 : count * (count - 1) ~/ 2;
}
