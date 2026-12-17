import 'package:collection/collection.dart';

import '../entities/gender.dart';
import '../entities/match_type.dart';
import '../entities/player_stats_pool.dart';
import '../entities/player_with_stats.dart';
import 'attendance_quality.dart';
import 'court_balance.dart';
import 'rotation_history.dart';

typedef RotationSelection = ({
  Set<String> playerIds,
  int longestRest,
  int consecutiveRestCount,
});

/// Searches attendance sets independently of team and court arrangement.
class RestRotationPlanner {
  static const _searchBudget = 30000;
  static const _maxEnumeratedPairs = 6;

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
    final compareRest = AttendanceQuality.forRotation(fixedMaleCount);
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
  // 同じ種目を続ける場合と、男女の枠を変えられる場合で候補を共有する。
  static _Candidate _scoreAttendance(
    Iterable<PlayerWithStats> selected,
    Iterable<PlayerWithStats> bench, {
    required Iterable<PlayerWithStats> forcedResting,
    required int slots,
    required int maxMale,
    required int maxFemale,
  }) {
    final nextRound = [...bench, ...forcedResting];
    final pairs = <(String, String)>[];
    final hasRestrictions =
        nextRound.any((p) => p.player.excludedPartnerId != null);
    if (!hasRestrictions && nextRound.length <= slots) {
      final men = nextRound.where((p) => p.player.gender == Gender.male).length;
      if (men <= maxMale && nextRound.length - men <= maxFemale) {
        return _Candidate(selected, bench, const [], const []);
      }
    }
    nextRound.sort(AttendanceQuality.nextPlayer);
    if (hasRestrictions) {
      final earlier = <String, PlayerWithStats>{};
      for (final player in nextRound) {
        final partner = earlier[player.player.excludedPartnerId];
        if (partner != null && partner.player.excludedPartnerId == player.id) {
          // 優先度順に並んでいるので、先に現れた人を残すのが初期案。
          pairs.add((partner.id, player.id));
        }
        earlier[player.id] = player;
      }
    }

    List<int> fill(Set<String> excluded, {required bool anyMatchTypes}) {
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
      // nextRound は連続休みの降順。取り出した休みも同じ順序になる。
      return forcedRests;
    }

    // ペアが多いときは、優先度の低い側を外す1通りだけにする。
    final choices = pairs.length > _maxEnumeratedPairs ? 1 : 1 << pairs.length;
    List<int>? sameTypes;
    List<int>? anyTypes;
    for (var mask = 0; mask < choices; mask++) {
      final excluded = {
        for (var i = 0; i < pairs.length; i++)
          if (mask & (1 << i) == 0) pairs[i].$2 else pairs[i].$1,
      };
      final rests = fill(excluded, anyMatchTypes: false);
      if (sameTypes == null ||
          AttendanceQuality.fewestAfterLongest(rests, sameTypes) < 0) {
        sameTypes = rests;
      }
      // 全員が出場できれば、男女の枠を外しても結果は同じ。
      if (sameTypes.isEmpty) {
        return _Candidate(selected, bench, const [], const []);
      }
      // 男女枠がなければ、各組の連続休みが長い側を残す初期案が最適。
      // 入れ替えても出場枠は増えず、より長い休みを解消できない。
      anyTypes ??= fill(excluded, anyMatchTypes: true);
      // 枠の制約を外した下限に達したら、残りの組み合わせでは改善できない。
      if (const ListEquality<int>().equals(sameTypes, anyTypes)) break;
    }
    return _Candidate(selected, bench, sameTypes!, anyTypes!);
  }

  ({RotationSelection? normal, RotationSelection? exception}) plan({
    required List<MatchType> matchTypes,
    required PlayerStatsPool pool,
    required Set<String> baselineIds,
    int? fixedMaleCount,
    Set<String> forcedRestIds = const {},
    bool compareGendersSeparately = false,
    Map<String, int> previousExtraRests = const {},
  }) {
    final available = pool.filterAvailable().all;
    final players = available
        .where((p) => !forcedRestIds.contains(p.id))
        .toList()
      ..sort(AttendanceQuality.nextPlayer);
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
    final compareRest = AttendanceQuality.forRotation(fixedMaleCount);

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
    final history = RotationHistory(
      pool: pool,
      available: available,
      forcedRestIds: forcedRestIds,
      slots: slots,
      window: (players.length / slots).ceil() + 1,
      byGender: compareGendersSeparately,
    );
    // 各候補のIDは確定後に変化しない。比較相手が変わっても履歴は同じ。
    int repetition(_Candidate c) =>
        c.repetitions ??= history.repetitions(c.ids);
    int overlap(_Candidate c) => c.overlap ??= history.overlap(c.ids);

    int compare(_Candidate a, _Candidate b) {
      final order = a.compareTo(b, repetition, compareRest);
      return order != 0 ? order : overlap(a).compareTo(overlap(b));
    }

    final arrivalIds = {
      for (final p in players)
        if (p.stats.firstArrivalRound) p.id,
    };
    final arrivalCount = baselineIds.intersection(arrivalIds).length;
    final baselineRepetition = repetition(baseline);
    late final pairCosts = RosterPairCosts(players);
    double cost(_Candidate candidate) => candidate.rosterCost ??= pairCosts
        .cost(players.where((p) => candidate.ids.contains(p.id)).toList());

    // 今回も連続休みになる人だけを比較。通常案の順位は変えない。
    final priorBurden = {
      for (final p in players)
        if (p.stats.consecutiveRests > 0 &&
            previousExtraRests.containsKey(p.id))
          p.id: previousExtraRests[p.id]!,
    };
    int burden(_Candidate candidate) => priorBurden.entries.fold<int>(
        0, (sum, e) => candidate.ids.contains(e.key) ? sum : sum + e.value);

    int compareAlternative(_Candidate a, _Candidate b) {
      final order = a.compareTo(b, repetition, compareRest);
      if (order != 0) return order;
      final load = burden(a).compareTo(burden(b));
      if (load != 0) return load;
      final difference = cost(a) - cost(b);
      if (difference.abs() > 1e-9) return difference.sign.toInt();
      return overlap(a).compareTo(overlap(b));
    }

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
      final score = repetition(result);
      final previous = bestByRepetition[score];
      if (previous == null ||
          (score < baselineRepetition
                  ? compareAlternative(result, previous)
                  : compare(result, previous)) <
              0) {
        bestByRepetition[score] = result;
      }
      if (compare(result, best) < 0) best = result;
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

    // nextPlayer の順に休憩者を追加するため、探索中も連続回数は降順になる。
    final partialRests = <int>[];
    void search(int index, int males, int females) {
      if (budget-- <= 0) return;
      final currentFresh = bestByRepetition[0];
      if (currentFresh != null && partialRests.isNotEmpty) {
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
        final streak = player.stats.consecutiveRests + 1;
        if (streak > 1) partialRests.add(streak);
        search(index + 1, males, females);
        if (streak > 1) partialRests.removeLast();
        bench.removeLast();
      }
    }

    search(0, 0, 0);
    if (compareGendersSeparately && budget <= 0 && repetition(best) > 0) {
      trySingleSwaps(best.ids);
    }
    final bestRepetition = repetition(best);
    _Candidate? alternative;
    for (final entry in bestByRepetition.entries) {
      if (entry.key < bestRepetition &&
          (alternative == null || compare(entry.value, alternative) < 0)) {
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
  int? repetitions;
  int? overlap;
  double? rosterCost;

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
    final sameTypes = AttendanceQuality.fewestAfterLongest(
        projectedRests, other.projectedRests);
    if (sameTypes != 0) return sameTypes;
    return AttendanceQuality.fewestAfterLongest(
        projectedRestsAnyTypes, other.projectedRestsAnyTypes);
  }

  int compareTo(
    _Candidate other,
    int Function(_Candidate) repetition,
    int Function(List<int>, List<int>) compareRest,
  ) {
    final rest = compareRest(restStreaks, other.restStreaks);
    if (rest != 0) return rest;
    // 次のラウンドの連続休みは、直近と同じ顔ぶれになることより重く見る。
    final nextRound = compareNextRound(other);
    if (nextRound != 0) return nextRound;
    final rotation = repetition(this).compareTo(repetition(other));
    if (rotation != 0) return rotation;
    return appearanceBalance.compareTo(other.appearanceBalance);
  }
}

List<int> _restStreaks(Iterable<PlayerWithStats> bench) => bench
    .map((p) => p.stats.consecutiveRests + 1)
    .where((streak) => streak > 1)
    .sorted((a, b) => b.compareTo(a));
