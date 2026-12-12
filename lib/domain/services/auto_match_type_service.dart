import 'package:collection/collection.dart';

import '../entities/court_settings.dart';
import '../entities/gender.dart';
import '../entities/match_type.dart';
import '../entities/player_stats_pool.dart';
import '../entities/player_with_stats.dart';
import 'rest_rotation_planner.dart';

typedef _Counts = ({int men, int women});

sealed class AutoMatchReason {
  final List<MatchType> comparedTypes;

  AutoMatchReason(List<MatchType> comparedTypes)
      : comparedTypes = List.unmodifiable(comparedTypes);
}

final class AutoMatchArrivalReason extends AutoMatchReason {
  AutoMatchArrivalReason(super.comparedTypes);
}

final class AutoMatchRestReason extends AutoMatchReason {
  final int streak;
  final int comparedCount;
  final int recommendedCount;

  AutoMatchRestReason(
    super.comparedTypes, {
    required this.streak,
    required this.comparedCount,
    required this.recommendedCount,
  });
}

final class AutoMatchAverageReason extends AutoMatchReason {
  final double comparedGap;
  final double recommendedGap;

  AutoMatchAverageReason(
    super.comparedTypes, {
    required this.comparedGap,
    required this.recommendedGap,
  });
}

/// The attendance and projected statistics for one recommended court setup.
class AutoMatchRecommendation {
  final List<MatchType> matchTypes;
  final Set<String> playerIds;
  final Set<String> forcedRestIds;
  final List<int> consecutiveRestStreaks;
  final List<String> restrictedRestPlayerNames;
  final int arrivalCount;
  final int maleCount;
  final int femaleCount;
  final double? projectedMaleAverage;
  final double? projectedFemaleAverage;
  final double? projectedAverageGap;
  final AutoMatchReason? reason;
  final PlayerStatsPool _pool;

  AutoMatchRecommendation._({
    required List<MatchType> matchTypes,
    required _AttendanceOption option,
    required _Attendance attendance,
    required PlayerStatsPool pool,
    this.reason,
    Set<String> forcedRestIds = const {},
  })  : matchTypes = List.unmodifiable(matchTypes),
        playerIds = Set.unmodifiable(option.selection.ids),
        forcedRestIds = Set.unmodifiable(forcedRestIds),
        consecutiveRestStreaks =
            List.unmodifiable(option.selection.restStreaks),
        restrictedRestPlayerNames = List.unmodifiable(
          _restrictedRestNames(
              pool, option.selection.ids.toSet(), forcedRestIds),
        ),
        arrivalCount = option.selection.arrivalCount,
        // 画面に出す人数と平均は、育児担当も含めた参加者全員のもの。
        // 種目を比べるときの平均（育児担当の夫婦を除く）とは別にする。
        maleCount = attendance.everyone.men,
        femaleCount = attendance.everyone.women,
        projectedMaleAverage = _average(
            attendance.everyoneTotals.men + option.counts.men,
            attendance.everyone.men),
        projectedFemaleAverage = _average(
            attendance.everyoneTotals.women + option.counts.women,
            attendance.everyone.women),
        projectedAverageGap = attendance.everyone.men == 0 ||
                attendance.everyone.women == 0
            ? null
            : ((attendance.everyoneTotals.men + option.counts.men) /
                        attendance.everyone.men -
                    (attendance.everyoneTotals.women + option.counts.women) /
                        attendance.everyone.women)
                .abs(),
        _pool = pool;

  static double? _average(int total, int count) =>
      count == 0 ? null : total / count;

  static Iterable<String> _restrictedRestNames(
    PlayerStatsPool pool,
    Set<String> selectedIds,
    Set<String> forcedRestIds,
  ) {
    final available = pool.active.filterAvailable().all;
    final partnersOfSelected = {
      for (final player in available)
        if (selectedIds.contains(player.id)) player.player.excludedPartnerId,
    };
    return available
        .where((p) =>
            !selectedIds.contains(p.id) &&
            (forcedRestIds.contains(p.id) ||
                partnersOfSelected.contains(p.id) ||
                selectedIds.contains(p.player.excludedPartnerId)))
        .map((p) => p.name);
  }

  bool matches(PlayerStatsPool pool, List<MatchType> types) =>
      identical(_pool, pool) &&
      const ListEquality<MatchType>().equals(matchTypes, types);
}

/// Compares court formats using feasible attendance, before pairing teams.
class AutoMatchTypeService {
  const AutoMatchTypeService();

  AutoMatchRecommendation? recommend(
    PlayerStatsPool pool,
    int courtCount,
    AutoCourtPolicy policy, {
    Set<String> forcedRestIds = const {},
  }) {
    final attendance = _Attendance(pool, courtCount * 4, forcedRestIds);
    for (var courts = courtCount; courts > 0; courts--) {
      List<MatchType> bestTypes = [];
      _AttendanceOption? best;
      _AttendanceOption? runnerUp;
      List<MatchType> runnerUpTypes = [];
      var bestPreferred = -1;
      var bestMixedCount = 0;
      for (var md = 0; md <= courts; md++) {
        for (var wd = 0; wd <= courts - md; wd++) {
          for (var xd = 0; xd <= courts - md - wd; xd++) {
            if (policy == AutoCourtPolicy.mix && (md != 0 || wd != 0) ||
                policy == AutoCourtPolicy.genderSeparated && xd != 0) {
              continue;
            }
            final fd = courts - md - wd - xd;
            final preferred = switch (policy) {
              AutoCourtPolicy.mix => xd,
              AutoCourtPolicy.genderSeparated => md + wd,
              AutoCourtPolicy.balance => md + wd + xd,
            };
            if (preferred < bestPreferred) continue;
            final option = attendance.bestFor(
              courts * 4,
              md * 4 + xd * 2,
              wd * 4 + xd * 2,
            );
            if (option == null) continue;
            final order = best == null ? -1 : attendance.compare(option, best);
            final fewerMixedOnTie = policy == AutoCourtPolicy.balance &&
                order == 0 &&
                xd < bestMixedCount;
            final types = [
              ...List.filled(wd, MatchType.femaleDoubles),
              ...List.filled(xd, MatchType.mixedDoubles),
              ...List.filled(md, MatchType.maleDoubles),
              ...List.filled(fd, MatchType.fixedDoubles),
            ];
            if (preferred > bestPreferred || order < 0 || fewerMixedOnTie) {
              // Only compare alternatives that use the same number of
              // courts and respect the selected policy to the same degree.
              runnerUp = preferred == bestPreferred ? best : null;
              runnerUpTypes = bestTypes;
              best = option;
              bestPreferred = preferred;
              bestMixedCount = xd;
              bestTypes = types;
            } else if (runnerUp == null ||
                attendance.compare(option, runnerUp) < 0) {
              runnerUp = option;
              runnerUpTypes = types;
            }
          }
        }
      }
      if (best != null) {
        return AutoMatchRecommendation._(
          matchTypes: bestTypes,
          option: best,
          reason: runnerUp == null
              ? null
              : attendance.explain(best, runnerUp, runnerUpTypes),
          attendance: attendance,
          pool: pool,
          forcedRestIds: forcedRestIds,
        );
      }
    }
    return null;
  }

  /// Suggests a feasible change for an unavailable manual court setup.
  AutoMatchRecommendation? suggestAlternative(
    PlayerStatsPool pool,
    List<MatchType> types, {
    Set<String> forcedRestIds = const {},
  }) {
    if (types.isEmpty) return null;
    for (var index = 0; index < types.length; index++) {
      if (types[index] == MatchType.fixedDoubles) continue;
      final alternative = List<MatchType>.of(types)
        ..[index] = MatchType.fixedDoubles;
      final result = evaluate(pool, alternative, forcedRestIds: forcedRestIds);
      if (result != null) return result;
    }
    return recommend(
      pool,
      types.length,
      AutoCourtPolicy.balance,
      forcedRestIds: forcedRestIds,
    );
  }

  AutoMatchRecommendation? evaluate(
    PlayerStatsPool pool,
    List<MatchType> types, {
    Set<String> forcedRestIds = const {},
  }) {
    if (types.isEmpty) return null;
    final slots = types.length * 4;
    final attendance = _Attendance(pool, slots, forcedRestIds);
    final option = attendance.bestFor(
      slots,
      types.requiredPlayerCount(isMale: true),
      types.requiredPlayerCount(isMale: false),
    );
    if (option == null) return null;
    return AutoMatchRecommendation._(
      matchTypes: types,
      option: option,
      attendance: attendance,
      pool: pool,
      forcedRestIds: forcedRestIds,
    );
  }
}

class _Attendance {
  /// 種目を比べるときの平均に使う人数と出場回数（育児担当の夫婦を除く）。
  final _Counts participants;
  final _Counts totals;

  /// 画面に出す、参加者全員の人数と出場回数。
  final _Counts everyone;
  final _Counts everyoneTotals;
  final Map<_Counts, _Selection> selections;

  factory _Attendance(PlayerStatsPool pool, int slots,
      [Set<String> forcedRestIds = const {}]) {
    final participants = pool.arrived.active.all
        .where((p) => !p.player.isEarlyDeparture)
        .toList();
    // 育児担当は、その夫婦の2人とも平均から除く。担当だけを除くと、夫2人が
    // 担当の試合では出場の少ない夫が男性の平均から抜け、妻は女性の平均に
    // 残るので、女性が遅れているように見えて男2・女10のような試合になる。
    final excludedFromAverage = {
      ...forcedRestIds,
      for (final p in participants)
        if (forcedRestIds.contains(p.player.excludedPartnerId)) p.id,
    };
    final averageParticipants =
        participants.where((p) => !excludedFromAverage.contains(p.id));
    final men =
        averageParticipants.where((p) => p.player.gender == Gender.male);
    final women =
        averageParticipants.where((p) => p.player.gender == Gender.female);
    final allMen = participants.where((p) => p.player.gender == Gender.male);
    final allWomen =
        participants.where((p) => p.player.gender == Gender.female);
    return _Attendance._(
      (men: men.length, women: women.length),
      (men: _totalMatches(men), women: _totalMatches(women)),
      (men: allMen.length, women: allWomen.length),
      (men: _totalMatches(allMen), women: _totalMatches(allWomen)),
      _search(participants.where((p) => !p.player.isMustRest).toList(), slots,
          forcedRestIds),
    );
  }

  _Attendance._(this.participants, this.totals, this.everyone,
      this.everyoneTotals, this.selections);

  static int _totalMatches(Iterable<PlayerWithStats> players) =>
      players.fold(0, (sum, p) => sum + p.stats.totalMatches);

  _AttendanceOption? bestFor(int slots, int minimumMen, int minimumWomen) {
    _AttendanceOption? best;
    for (var men = minimumMen; men <= slots - minimumWomen; men++) {
      final counts = (men: men, women: slots - men);
      final selection = selections[counts];
      if (selection == null) continue;
      final option = (counts: counts, selection: selection);
      if (best == null || compare(option, best) < 0) best = option;
    }
    return best;
  }

  int compare(_AttendanceOption a, _AttendanceOption b) {
    final arrivals =
        b.selection.arrivalCount.compareTo(a.selection.arrivalCount);
    if (arrivals != 0) return arrivals;
    final rests = a.selection.compareRests(b.selection);
    if (rests != 0) return rests;
    return _averageGap(a.counts).compareTo(_averageGap(b.counts));
  }

  AutoMatchReason? explain(
    _AttendanceOption recommended,
    _AttendanceOption compared,
    List<MatchType> comparedTypes,
  ) {
    if (recommended.selection.arrivalCount > compared.selection.arrivalCount) {
      return AutoMatchArrivalReason(comparedTypes);
    }
    final rests = recommended.selection.restStreaks;
    final otherRests = compared.selection.restStreaks;
    if (recommended.selection.compareRests(compared.selection) < 0) {
      for (final streak in otherRests.toSet()) {
        final before = otherRests.where((value) => value == streak).length;
        final after = rests.where((value) => value == streak).length;
        if (before != after) {
          return AutoMatchRestReason(
            comparedTypes,
            streak: streak,
            comparedCount: before,
            recommendedCount: after,
          );
        }
      }
    }
    final gap = _averageGap(recommended.counts);
    final otherGap = _averageGap(compared.counts);
    if (gap >= otherGap) return null;
    final divisor = participants.men * participants.women;
    return AutoMatchAverageReason(
      comparedTypes,
      comparedGap: otherGap / divisor,
      recommendedGap: gap / divisor,
    );
  }

  int _averageGap(_Counts assigned) {
    if (participants.men == 0 || participants.women == 0) return 0;
    // The denominator is shared by every option, so compare exact integers.
    return ((totals.men + assigned.men) * participants.women -
            (totals.women + assigned.women) * participants.men)
        .abs();
  }

  static Map<_Counts, _Selection> _search(
    List<PlayerWithStats> available,
    int slots,
    Set<String> forcedRestIds,
  ) {
    final byId = {for (final player in available) player.id: player};
    final conflicts = {for (final id in byId.keys) id: <String>{}};
    for (final player in available) {
      final partner = player.player.excludedPartnerId;
      if (partner == null ||
          partner == player.id ||
          !byId.containsKey(partner)) {
        continue;
      }
      conflicts[player.id]!.add(partner);
      conflicts[partner]!.add(player.id);
    }

    // Process linked players together so equivalent partial selections merge
    // as soon as their remaining conflicts and gender totals are identical.
    final order = <String>[];
    final visited = <String>{};
    for (final start in byId.keys) {
      final pending = [start];
      while (pending.isNotEmpty) {
        final id = pending.removeLast();
        if (!visited.add(id)) continue;
        order.add(id);
        pending.addAll(conflicts[id]!);
      }
    }
    final indices = {for (var i = 0; i < order.length; i++) order[i]: i};
    var states = {
      (men: 0, women: 0, blocked: ''): (
        blocked: <int>[],
        selection: const _Selection([], [], 0, 0),
      ),
    };

    for (var i = 0; i < order.length; i++) {
      final player = byId[order[i]]!;
      final futureConflicts = conflicts[player.id]!
          .map((id) => indices[id]!)
          .where((index) => index > i)
          .toList();
      final next = <({int men, int women, String blocked}),
          ({List<int> blocked, _Selection selection})>{};

      void add(int men, int women, List<int> blocked, _Selection selection) {
        final key = (men: men, women: women, blocked: blocked.join(','));
        final previous = next[key]?.selection;
        if (previous == null || selection.compareTo(previous) < 0) {
          next[key] = (blocked: blocked, selection: selection);
        }
      }

      for (final entry in states.entries) {
        final state = entry.value;
        final blocked = state.blocked.where((index) => index > i).toList();
        final men = entry.key.men;
        final women = entry.key.women;
        add(men, women, blocked, state.selection.rest(player));
        if (men + women < slots &&
            !state.blocked.contains(i) &&
            !forcedRestIds.contains(player.id)) {
          final male = player.player.gender == Gender.male;
          add(
            men + (male ? 1 : 0),
            women + (male ? 0 : 1),
            {...blocked, ...futureConflicts}.toList()..sort(),
            state.selection.play(player),
          );
        }
      }
      states = next;
    }

    return {
      for (final entry in states.entries)
        (men: entry.key.men, women: entry.key.women): entry.value.selection,
    };
  }
}

typedef _AttendanceOption = ({_Counts counts, _Selection selection});

class _Selection {
  final List<String> ids;
  final List<int> restStreaks;
  final int appearanceBalance;
  final int arrivalCount;

  const _Selection(
      this.ids, this.restStreaks, this.appearanceBalance, this.arrivalCount);

  _Selection rest(PlayerWithStats player) {
    final streak = player.stats.consecutiveRests + 1;
    if (streak < 2) return this;
    return _Selection(
      ids,
      [...restStreaks, streak]..sort((a, b) => b.compareTo(a)),
      appearanceBalance,
      arrivalCount,
    );
  }

  _Selection play(PlayerWithStats player) => _Selection(
      [...ids, player.id],
      restStreaks,
      appearanceBalance + player.stats.appearanceBalance,
      arrivalCount + (player.stats.firstArrivalRound ? 1 : 0));

  int compareRests(_Selection other) =>
      compareConsecutiveRestStreaks(restStreaks, other.restStreaks);

  int compareTo(_Selection other) {
    final arrivals = other.arrivalCount.compareTo(arrivalCount);
    if (arrivals != 0) return arrivals;
    final rests = compareRests(other);
    return rests == 0
        ? appearanceBalance.compareTo(other.appearanceBalance)
        : rests;
  }
}
