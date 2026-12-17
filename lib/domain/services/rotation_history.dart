import 'dart:math';

import '../algorithm/group_history.dart';
import '../entities/gender.dart';
import '../entities/player_stats_pool.dart';
import '../entities/player_with_stats.dart';

/// 休憩調整用の履歴。自動設定では男女別、手動設定では全員で比較する。
class RotationHistory {
  final List<_Group> _groups;

  RotationHistory._(this._groups);

  factory RotationHistory({
    required PlayerStatsPool pool,
    required List<PlayerWithStats> available,
    required Set<String> forcedRestIds,
    required int slots,
    required int window,
    required bool byGender,
  }) {
    _Group group(Set<String> members, Iterable<Set<String>> newestFirst) {
      final recent = <Set<String>>[];
      for (final ids in newestFirst.take(window)) {
        if (!members.containsAll(ids)) break;
        // 対象外の回も位置を残し、過去の回を直前扱いしない。
        final skip = (!byGender && ids.length != slots) ||
            ids.any(forcedRestIds.contains);
        recent.add(skip ? const <String>{} : ids);
      }
      return _Group(members, recent);
    }

    final men = pool.previousMaleSelections;
    final women = pool.previousFemaleSelections;
    if (byGender) {
      return RotationHistory._([
        for (final gender in Gender.values)
          group({
            for (final p in available)
              if (p.player.gender == gender) p.id
          }, (gender == Gender.male ? men : women).reversed),
      ]);
    }
    Iterable<Set<String>> combined() sync* {
      for (var i = min(men.length, women.length) - 1; i >= 0; i--) {
        yield {...men[i], ...women[i]};
      }
    }

    return RotationHistory._([
      group({for (final p in available) p.id}, combined())
    ]);
  }

  /// 完全一致だけを追加の連続休みを提案する根拠にする。
  int repetitions(Set<String> ids) {
    var count = 0;
    for (final group in _groups) {
      // recent の各集合は members の部分集合。比較用の集合を作らず人数を照合する。
      var size = 0;
      for (final id in ids) {
        if (group.members.contains(id)) size++;
      }
      if (size > 0 &&
          group.recent.any((p) => p.length == size && ids.containsAll(p))) {
        count++;
      }
    }
    return count;
  }

  /// 部分一致は公平性も同じ候補の比較にだけ使う。
  int overlap(Set<String> ids) => _groups.fold(
      0,
      (sum, group) =>
          sum +
          GroupHistory.overlap(ids.intersection(group.members), group.recent,
              group.members.length));
}

class _Group {
  const _Group(this.members, this.recent);
  final Set<String> members;
  final List<Set<String>> recent;
}
