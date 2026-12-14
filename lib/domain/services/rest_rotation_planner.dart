import 'dart:math';

import 'package:collection/collection.dart';

import '../entities/gender.dart';
import '../entities/match_type.dart';
import '../entities/player_stats_pool.dart';
import '../entities/player_with_stats.dart';

typedef RotationSelection = ({
  Set<String> playerIds,
  int longestRest,
  int consecutiveRestCount,
});

/// Searches attendance sets independently of team and court arrangement.
class RestRotationPlanner {
  static const _searchBudget = 30000;
  static const _maxEnumeratedPairs = 6;

  static String _lowerPriority(
    (String, String) pair,
    List<PlayerWithStats> ordered,
  ) {
    final (a, b) = pair;
    return ordered.indexWhere((p) => p.id == a) >
            ordered.indexWhere((p) => p.id == b)
        ? a
        : b;
  }

  static String _higherPriority(
    (String, String) pair,
    List<PlayerWithStats> ordered,
  ) {
    final (a, b) = pair;
    return _lowerPriority(pair, ordered) == a ? b : a;
  }

  static int _byNextRoundPriority(PlayerWithStats a, PlayerWithStats b) {
    final restOrder = b.stats.consecutiveRests.compareTo(
      a.stats.consecutiveRests,
    );
    return restOrder != 0
        ? restOrder
        : a.stats.appearanceBalance.compareTo(b.stats.appearanceBalance);
  }

  ({RotationSelection selection, Set<String> requiredMixedIds})?
      planMixedPairRecall({
    required List<MatchType> matchTypes,
    required PlayerStatsPool pool,
    required Set<String> playingIds,
    required Set<String> mixedIds,
    required Set<String> pairedMixedIds,
    required Set<String> forcedRestIds,
    int? fixedMaleCount,
  }) {
    if (mixedIds.isEmpty || pairedMixedIds.length == mixedIds.length) {
      return null;
    }
    final available = pool.active.filterAvailable().all;
    final players =
        available.where((p) => !forcedRestIds.contains(p.id)).toList();
    final byId = {for (final player in players) player.id: player};
    bool excludedTogether(PlayerWithStats a, PlayerWithStats b) =>
        a.player.excludedPartnerId == b.id ||
        b.player.excludedPartnerId == a.id;

    final recalls = <(String, PlayerWithStats)>[];
    for (final anchorId in mixedIds.difference(pairedMixedIds)) {
      final anchor = byId[anchorId];
      final partner = byId[anchor?.player.mixedPartnerId];
      if (anchor != null &&
          partner != null &&
          partner.player.mixedPartnerId == anchorId &&
          partner.player.gender != anchor.player.gender &&
          !playingIds.contains(partner.id) &&
          !players.any((other) =>
              playingIds.contains(other.id) &&
              excludedTogether(partner, other))) {
        recalls.add((anchorId, partner));
      }
    }
    final slots = matchTypes.length * 4;
    if (recalls.isEmpty ||
        playingIds.length != slots ||
        !playingIds.every(byId.containsKey)) {
      return null;
    }
    final maxMale =
        fixedMaleCount ?? slots - matchTypes.requiredPlayerCount(isMale: false);
    final maxFemale = fixedMaleCount == null
        ? slots - matchTypes.requiredPlayerCount(isMale: true)
        : slots - fixedMaleCount;
    final compareRest =
        fixedMaleCount == null ? _compareRest : compareConsecutiveRestStreaks;
    final forcedResting = available.where((p) => forcedRestIds.contains(p.id));

    _Candidate score(Set<String> ids) => _scoreAttendance(
          players.where((p) => ids.contains(p.id)),
          players.where((p) => !ids.contains(p.id)),
          forcedResting: forcedResting,
          slots: slots,
          maxMale: maxMale,
          maxFemale: maxFemale,
        );

    final requiredMixedIds = Set<String>.of(pairedMixedIds);
    var current = score(playingIds);
    for (final (anchorId, incoming) in recalls) {
      if (requiredMixedIds.length >= mixedIds.length) break;
      if (!current.ids.contains(anchorId) ||
          current.ids.contains(incoming.id)) {
        continue;
      }

      _Candidate? best;
      for (final outgoing in players) {
        if (!current.ids.contains(outgoing.id) ||
            outgoing.player.gender != incoming.player.gender ||
            requiredMixedIds.contains(outgoing.id) ||
            (outgoing.stats.firstArrivalRound &&
                !incoming.stats.firstArrivalRound)) {
          continue;
        }

        final ids = {...current.ids}
          ..remove(outgoing.id)
          ..add(incoming.id);
        if (players.any((other) =>
            ids.contains(other.id) && excludedTogether(incoming, other))) {
          continue;
        }
        final candidate = score(ids);
        if (compareRest(candidate.restStreaks, current.restStreaks) > 0 ||
            candidate.compareNextRound(current) > 0 ||
            candidate.appearanceBalance > current.appearanceBalance) {
          continue;
        }
        if (best == null ||
            candidate.compareTo(best, (_) => 0, compareRest) < 0) {
          best = candidate;
        }
      }

      if (best != null) {
        current = best;
        requiredMixedIds.addAll([anchorId, incoming.id]);
      }
    }

    return requiredMixedIds.length == pairedMixedIds.length
        ? null
        : (selection: current.selection, requiredMixedIds: requiredMixedIds);
  }

  // 同じコート設定で次のラウンドを作ったときに、連続で休むことになる人の
  // 休み回数（どう組んでもこれだけは避けられない最小の分）。候補は今休む人と
  // 休み指定の人。男女の上限と同時出場制限で入れない人が、次も休みになる。
  //
  // 同時出場制限がなければ、連続休みの長い順に空き枠へ入れるのが最善になる
  // （枠と男女の上限だけの制約なので、長い順に取れば取り残しが最小になる）。
  // 2人とも候補にいる同時出場制限のペアは、どちらを外すかを全通り試す。
  //
  // 自動設定では次のラウンドの種目が変わり、男女の人数も変わることがある。
  // [anyMatchTypes] のときは男女の上限を外して、枠と同時出場制限だけで見積もる。
  static List<int> _projectedRests(
    Iterable<PlayerWithStats> bench, {
    required Iterable<PlayerWithStats> forcedResting,
    required int slots,
    required int maxMale,
    required int maxFemale,
    bool anyMatchTypes = false,
  }) {
    final nextRound = [...bench, ...forcedResting]..sort(_byNextRoundPriority);
    final byId = {for (final p in nextRound) p.id: p};
    final pairs = <(String, String)>[
      for (final p in nextRound)
        if (byId[p.player.excludedPartnerId] case final partner?)
          if (partner.player.excludedPartnerId == p.id &&
              p.id.compareTo(partner.id) < 0)
            (p.id, partner.id),
    ];

    List<int> fill(Set<String> excluded) {
      var males = 0;
      var females = 0;
      final forcedRests = <int>[];
      for (final player in nextRound) {
        final male = player.player.gender == Gender.male;
        if (excluded.contains(player.id) ||
            males + females == slots ||
            !anyMatchTypes &&
                (male ? males == maxMale : females == maxFemale)) {
          forcedRests.add(player.stats.consecutiveRests + 2);
        } else if (male) {
          males++;
        } else {
          females++;
        }
      }
      return forcedRests..sort((a, b) => b.compareTo(a));
    }

    // ペアが多いときは、優先度の低い側を外す1通りだけにする。
    final choices = pairs.length > _maxEnumeratedPairs ? 1 : 1 << pairs.length;
    List<int>? best;
    for (var mask = 0; mask < choices; mask++) {
      final excluded = {
        for (var i = 0; i < pairs.length; i++)
          if (mask & (1 << i) == 0)
            _lowerPriority(pairs[i], nextRound)
          else
            _higherPriority(pairs[i], nextRound),
      };
      final rests = fill(excluded);
      if (best == null || _compareRest(rests, best) < 0) best = rests;
    }
    return best!;
  }

  static _Candidate _scoreAttendance(
    Iterable<PlayerWithStats> selected,
    Iterable<PlayerWithStats> bench, {
    required Iterable<PlayerWithStats> forcedResting,
    required int slots,
    required int maxMale,
    required int maxFemale,
  }) {
    List<int> projected({bool anyMatchTypes = false}) => _projectedRests(
          bench,
          forcedResting: forcedResting,
          slots: slots,
          maxMale: maxMale,
          maxFemale: maxFemale,
          anyMatchTypes: anyMatchTypes,
        );

    return _Candidate(
      selected,
      bench,
      projected(),
      projected(anyMatchTypes: true),
    );
  }

  ({RotationSelection? normal, RotationSelection? exception}) plan({
    required List<MatchType> matchTypes,
    required PlayerStatsPool pool,
    required Set<String> baselineIds,
    int? fixedMaleCount,
    Set<String> forcedRestIds = const {},
    bool compareGendersSeparately = false,
  }) {
    final available = pool.filterAvailable().all;
    final players = available
        .where((p) => !forcedRestIds.contains(p.id))
        .toList()
      ..sort(_byNextRoundPriority);
    // 休みを指定された人も、次のラウンドでは出場の候補になる。
    final forcedResting =
        available.where((p) => forcedRestIds.contains(p.id)).toList();
    final slots = matchTypes.length * 4;
    if (slots == 0 || slots >= players.length) {
      return (normal: null, exception: null);
    }

    if (baselineIds.length != slots ||
        !players.map((p) => p.id).toSet().containsAll(baselineIds)) {
      return (normal: null, exception: null);
    }
    final requiredMale = matchTypes.requiredPlayerCount(isMale: true);
    final requiredFemale = matchTypes.requiredPlayerCount(isMale: false);
    final maxMale = fixedMaleCount ?? slots - requiredFemale;
    final maxFemale =
        fixedMaleCount == null ? slots - requiredMale : slots - fixedMaleCount;
    final compareRest =
        fixedMaleCount == null ? _compareRest : compareConsecutiveRestStreaks;

    _Candidate candidate(
      Iterable<PlayerWithStats> selected,
      Iterable<PlayerWithStats> bench,
    ) =>
        _scoreAttendance(
          selected,
          bench,
          forcedResting: forcedResting,
          slots: slots,
          maxMale: maxMale,
          maxFemale: maxFemale,
        );

    final baseline = candidate(
      players.where((p) => baselineIds.contains(p.id)),
      players.where((p) => !baselineIds.contains(p.id)),
    );
    final recent = <Set<String>>[];
    final availableIds = available.map((p) => p.id).toSet();
    final historyLength = min(
      pool.previousMaleSelections.length,
      pool.previousFemaleSelections.length,
    );
    final rotationWindow = (players.length / slots).ceil() + 1;
    // Count actual rounds so alternating court counts can still be detected.
    final firstRecentIndex = max(0, historyLength - rotationWindow);
    if (!compareGendersSeparately) {
      for (var i = historyLength - 1; i >= firstRecentIndex; i--) {
        final ids = {
          ...pool.previousMaleSelections[i],
          ...pool.previousFemaleSelections[i],
        };
        if (!availableIds.containsAll(ids)) break;
        if (ids.length == slots && !ids.any(forcedRestIds.contains)) {
          recent.add(ids);
        }
      }
    }

    final males = {
      for (final player in available)
        if (player.player.gender == Gender.male) player.id,
    };
    final females = {
      for (final player in available)
        if (player.player.gender == Gender.female) player.id,
    };

    List<Set<String>> genderHistory(
      List<Set<String>> history,
      Set<String> eligibleIds,
    ) =>
        history.reversed
            .take(rotationWindow)
            .takeWhile(eligibleIds.containsAll)
            .where((ids) => ids.isNotEmpty && !ids.any(forcedRestIds.contains))
            .toList();

    final recentMales = compareGendersSeparately
        ? genderHistory(pool.previousMaleSelections, males)
        : const <Set<String>>[];
    final recentFemales = compareGendersSeparately
        ? genderHistory(pool.previousFemaleSelections, females)
        : const <Set<String>>[];

    bool repeats(Set<String> ids, List<Set<String>> history) =>
        history.any((prior) => const SetEquality<String>().equals(prior, ids));

    int repetition(Set<String> ids) {
      if (!compareGendersSeparately) return repeats(ids, recent) ? 1 : 0;
      return (repeats(ids.intersection(males), recentMales) ? 1 : 0) +
          (repeats(ids.intersection(females), recentFemales) ? 1 : 0);
    }

    final arrivalIds = {
      for (final p in players)
        if (p.stats.firstArrivalRound) p.id,
    };
    final arrivalCount = baselineIds.intersection(arrivalIds).length;
    final baselineRepetition = repetition(baselineIds);
    // 今のラウンドの休みに問題がなくても、次のラウンドで誰か（同時出場制限の
    // 2人に限らない）が連続で休むことになる組み方なら、選び方を探し直す。
    final onlyNextRound = baseline.longestRest < 2 && baselineRepetition == 0;
    if (onlyNextRound &&
        baseline.projectedRests.isEmpty &&
        baseline.projectedRestsAnyTypes.isEmpty) {
      return (normal: null, exception: null);
    }

    final selected = <PlayerWithStats>[];
    final bench = <PlayerWithStats>[];
    _Candidate best = baseline;
    final bestByRepetition = <int, _Candidate>{};
    var budget = _searchBudget;

    void consider(_Candidate result) {
      // The starting selection maximizes first arrivals for these court types.
      // Keep that priority in the normal plan and in any optional alternative.
      if (arrivalIds.isNotEmpty &&
          result.ids.intersection(arrivalIds).length < arrivalCount) {
        return;
      }
      final score = repetition(result.ids);
      final previous = bestByRepetition[score];
      if (previous == null ||
          result.compareTo(previous, repetition, compareRest) < 0) {
        bestByRepetition[score] = result;
      }
      if (result.compareTo(best, repetition, compareRest) < 0) best = result;
    }

    void trySingleSwaps(Set<String> ids) {
      final playing = players.where((p) => ids.contains(p.id)).toList();
      final resting = players.where((p) => !ids.contains(p.id)).toList();
      for (final outgoing in playing) {
        for (final incoming in resting) {
          if (outgoing.player.gender != incoming.player.gender ||
              playing.any((other) =>
                  other.id != outgoing.id &&
                  (other.player.excludedPartnerId == incoming.id ||
                      incoming.player.excludedPartnerId == other.id))) {
            continue;
          }
          final nextIds = {...ids}
            ..remove(outgoing.id)
            ..add(incoming.id);
          consider(candidate(
            players.where((p) => nextIds.contains(p.id)),
            players.where((p) => !nextIds.contains(p.id)),
          ));
        }
      }
    }

    if (compareGendersSeparately && baselineRepetition > 0) {
      trySingleSwaps(baselineIds);
    }

    void search(int index, int males, int females) {
      if (budget-- <= 0) return;
      final currentFresh = bestByRepetition[0];
      if (currentFresh != null && bench.isNotEmpty) {
        final partialRests = _restStreaks(bench);
        if (compareRest(partialRests, currentFresh.restStreaks) > 0 &&
            compareRest(partialRests, best.restStreaks) > 0) {
          return;
        }
      }
      final remaining = players.length - index;
      if (selected.length + remaining < slots ||
          males > maxMale ||
          females > maxFemale) {
        return;
      }
      if (index == players.length) {
        consider(candidate(selected, bench));
        return;
      }

      final player = players[index];
      if (selected.length < slots &&
          !selected.any(
            (other) =>
                other.player.excludedPartnerId == player.id ||
                player.player.excludedPartnerId == other.id,
          )) {
        selected.add(player);
        final male = player.player.gender == Gender.male;
        search(index + 1, males + (male ? 1 : 0), females + (male ? 0 : 1));
        selected.removeLast();
      }
      if (bench.length < players.length - slots) {
        bench.add(player);
        search(index + 1, males, females);
        bench.removeLast();
      }
    }

    search(0, 0, 0);
    if (compareGendersSeparately && budget <= 0 && repetition(best.ids) > 0) {
      trySingleSwaps(best.ids);
    }
    final bestRepetition = repetition(best.ids);
    _Candidate? alternative;
    for (final entry in bestByRepetition.entries) {
      if (entry.key < bestRepetition &&
          (alternative == null ||
              entry.value.compareTo(alternative, repetition, compareRest) <
                  0)) {
        alternative = entry.value;
      }
    }
    // After a truncated search, only offer the smallest possible increase
    // in the rest profile: adding one two-round rest.
    final minimumIncrease = [...best.restStreaks, 2];
    final needsConsent = alternative != null &&
        compareRest(alternative.restStreaks, best.restStreaks) > 0 &&
        (budget > 0 ||
            compareGendersSeparately &&
                const ListEquality<int>().equals(
                  alternative.restStreaks,
                  minimumIncrease,
                ));
    // 次のラウンドのためだけに探したときは、次のラウンドが良くなる場合に限って
    // 選び方を変える。
    final keepBaseline =
        const SetEquality<String>().equals(best.ids, baselineIds) ||
            onlyNextRound && best.compareNextRound(baseline) >= 0;
    return (
      normal: keepBaseline ? null : best.selection,
      exception: needsConsent ? alternative.selection : null,
    );
  }
}

class _Candidate {
  final Set<String> ids;
  final List<int> restStreaks;
  final List<int> projectedRests;
  final List<int> projectedRestsAnyTypes;
  final int appearanceBalance;

  _Candidate(
    Iterable<PlayerWithStats> selected,
    Iterable<PlayerWithStats> bench,
    this.projectedRests,
    this.projectedRestsAnyTypes,
  )   : ids = selected.map((p) => p.id).toSet(),
        restStreaks = _restStreaks(bench),
        appearanceBalance =
            selected.fold(0, (sum, p) => sum + p.stats.appearanceBalance);

  int get longestRest => restStreaks.firstOrNull ?? 1;

  RotationSelection get selection => (
        playerIds: ids,
        longestRest: longestRest,
        consecutiveRestCount: restStreaks.length,
      );

  /// 次のラウンドの見積もりを比べる。同じ種目で作った場合が同じなら、
  /// 種目が変わった場合も考える。
  int compareNextRound(_Candidate other) {
    final sameTypes = _compareRest(projectedRests, other.projectedRests);
    if (sameTypes != 0) return sameTypes;
    return _compareRest(projectedRestsAnyTypes, other.projectedRestsAnyTypes);
  }

  int compareTo(
    _Candidate other,
    int Function(Set<String>) repetition,
    int Function(List<int>, List<int>) compareRest,
  ) {
    final rest = compareRest(restStreaks, other.restStreaks);
    if (rest != 0) return rest;
    // 次のラウンドの連続休みは、直近と同じ顔ぶれになることより重く見る。
    final nextRound = compareNextRound(other);
    if (nextRound != 0) return nextRound;
    final rotation = repetition(ids).compareTo(repetition(other.ids));
    if (rotation != 0) return rotation;
    return appearanceBalance.compareTo(other.appearanceBalance);
  }
}

List<int> _restStreaks(Iterable<PlayerWithStats> bench) => bench
    .map((p) => p.stats.consecutiveRests + 1)
    .where((streak) => streak > 1)
    .sorted((a, b) => b.compareTo(a));

int _compareRest(List<int> left, List<int> right) {
  final longest = (left.firstOrNull ?? 1).compareTo(right.firstOrNull ?? 1);
  if (longest != 0) return longest;
  final count = left.length.compareTo(right.length);
  if (count != 0) return count;
  for (var i = 1; i < left.length; i++) {
    final order = left[i].compareTo(right[i]);
    if (order != 0) return order;
  }
  return 0;
}

// The inputs are ordered longest-first. Additional rests of a given length
// matter only after all longer streaks have been compared.
int compareConsecutiveRestStreaks(List<int> left, List<int> right) {
  for (var i = 0; i < min(left.length, right.length); i++) {
    final order = left[i].compareTo(right[i]);
    if (order != 0) return order;
  }
  return left.length.compareTo(right.length);
}
