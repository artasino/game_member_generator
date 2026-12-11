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

  ({RotationSelection? normal, RotationSelection? exception}) plan({
    required List<MatchType> matchTypes,
    required PlayerStatsPool pool,
    required Set<String> baselineIds,
    int? fixedMaleCount,
    Set<String> forcedRestIds = const {},
    bool compareGendersSeparately = false,
  }) {
    final available = pool.filterAvailable().all;
    int byNextRoundPriority(PlayerWithStats a, PlayerWithStats b) {
      final restOrder = b.stats.consecutiveRests.compareTo(
        a.stats.consecutiveRests,
      );
      return restOrder != 0
          ? restOrder
          : a.stats.appearanceBalance.compareTo(b.stats.appearanceBalance);
    }

    final players = available
        .where((p) => !forcedRestIds.contains(p.id))
        .toList()
      ..sort(byNextRoundPriority);
    // 休みを指定された人も、次のラウンドでは出場の候補になる。
    final forcedResting =
        available.where((p) => forcedRestIds.contains(p.id)).toList();
    final availableById = {for (final p in available) p.id: p};
    // 同時出場制限の相手（相手も同じ人を指しているときだけ）。
    String? linkedPartner(PlayerWithStats player) {
      final partner = availableById[player.player.excludedPartnerId];
      return partner != null && partner.player.excludedPartnerId == player.id
          ? partner.id
          : null;
    }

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

    // A lower bound for the next round with the same court settings. Players
    // who already rested get the available places in longest-streak order.
    // Exclusion partners cannot both take a place, so resting both of them
    // now makes one of them rest again next round.
    List<int> projectedRests(Iterable<PlayerWithStats> bench) {
      var males = 0;
      var females = 0;
      final forcedRests = <int>[];
      final placed = <String>{};
      final nextRound = [...bench, ...forcedResting]..sort(byNextRoundPriority);
      for (final player in nextRound) {
        final male = player.player.gender == Gender.male;
        final partner = linkedPartner(player);
        if (males + females == slots ||
            (male ? males == maxMale : females == maxFemale) ||
            (partner != null && placed.contains(partner))) {
          forcedRests.add(player.stats.consecutiveRests + 2);
          continue;
        }
        placed.add(player.id);
        if (male) {
          males++;
        } else {
          females++;
        }
      }
      return forcedRests;
    }

    _Candidate candidate(
      Iterable<PlayerWithStats> selected,
      Iterable<PlayerWithStats> bench,
    ) =>
        _Candidate(selected, bench, projectedRests(bench));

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
    // 同時出場制限の2人がそろって休むと、次のラウンドで片方がまた休むことになる。
    // そうなる組み方なら、今のラウンドの選び方を探し直す。
    final restsWholePair = players.any((p) {
      if (baselineIds.contains(p.id)) return false;
      final partner = linkedPartner(p);
      return partner != null && !baselineIds.contains(partner);
    });
    if (baseline.longestRest < 2 &&
        baselineRepetition == 0 &&
        !restsWholePair) {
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
    return (
      normal: const SetEquality<String>().equals(best.ids, baselineIds)
          ? null
          : best.selection,
      exception: needsConsent ? alternative.selection : null,
    );
  }
}

class _Candidate {
  final Set<String> ids;
  final List<int> restStreaks;
  final List<int> projectedRests;
  final int appearanceBalance;

  _Candidate(
    Iterable<PlayerWithStats> selected,
    Iterable<PlayerWithStats> bench,
    this.projectedRests,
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

  int compareTo(
    _Candidate other,
    int Function(Set<String>) repetition,
    int Function(List<int>, List<int>) compareRest,
  ) {
    final rest = compareRest(restStreaks, other.restStreaks);
    if (rest != 0) return rest;
    final rotation = repetition(ids).compareTo(repetition(other.ids));
    if (rotation != 0) return rotation;
    final nextRound = _compareRest(projectedRests, other.projectedRests);
    if (nextRound != 0) return nextRound;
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
