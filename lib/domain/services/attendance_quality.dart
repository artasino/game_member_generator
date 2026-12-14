import 'dart:math';

import '../entities/player_with_stats.dart';

/// 比較結果が負なら左の案を優先する。連続休みは2回以上を長い順に並べる。
abstract final class AttendanceQuality {
  /// 自動種目・出場者選択・育児担当で共通の優先順位。
  static int compare({
    required int arrivals,
    required int otherArrivals,
    required List<int> rests,
    required List<int> otherRests,
  }) {
    final order = otherArrivals.compareTo(arrivals);
    return order != 0 ? order : longestFirst(rests, otherRests);
  }

  /// 長い連続休みから順に、その人数を最小化する。
  static int longestFirst(List<int> left, List<int> right) {
    for (var i = 0; i < min(left.length, right.length); i++) {
      final order = left[i].compareTo(right[i]);
      if (order != 0) return order;
    }
    return left.length.compareTo(right.length);
  }

  /// 男女枠が未確定の調整・次回予測では最長が同じならまず総人数を見る。
  static int fewestAfterLongest(List<int> left, List<int> right) {
    final longest = (left.firstOrNull ?? 1).compareTo(right.firstOrNull ?? 1);
    if (longest != 0) return longest;
    final count = left.length.compareTo(right.length);
    return count != 0 ? count : longestFirst(left, right);
  }

  static int Function(List<int>, List<int>) forRotation(int? fixedMaleCount) =>
      fixedMaleCount == null ? fewestAfterLongest : longestFirst;

  /// 次回に入れたい人を先にする。休ませる人を探す場合は引数を逆にする。
  static int nextPlayer(PlayerWithStats a, PlayerWithStats b) {
    final rests = b.stats.consecutiveRests.compareTo(a.stats.consecutiveRests);
    return rests != 0
        ? rests
        : a.stats.appearanceBalance.compareTo(b.stats.appearanceBalance);
  }
}
