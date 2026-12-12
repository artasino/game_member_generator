import 'dart:math';

import '../entities/court_settings.dart';
import '../entities/gender.dart';
import '../entities/player_stats.dart';
import '../entities/player_stats_pool.dart';
import '../entities/player_with_stats.dart';
import '../entities/session.dart';
import 'auto_match_type_service.dart';
import 'rest_rotation_planner.dart';

typedef ChildcareOption = ({
  Set<String> childcareIds,
  AutoMatchRecommendation recommendation,
  int repetition,

  /// 各夫婦のもう片方が育児担当になる次の試合で、連続して休む人の休み回数。
  List<int> nextRestStreaks,

  /// この試合と次の試合のうち、組める種目の組み合わせが少ない方の数。
  /// 例えば男9人で夫2人が担当になると男7人になり、男子ダブルス2面が組めない。
  int matchTypeChoices,

  /// この試合と次の試合のうち、男女の出場の偏りが大きい方の偏り。
  /// 出場する男性の人数が、男女の人数比どおりの人数から最小でいくつずれるか。
  double genderGap,
});

class ChildcareRotationPlanner {
  const ChildcareRotationPlanner();

  static const _historyLength = 4;
  static const _minimumImprovement = 2;
  static const _searchBudget = 64;

  ({ChildcareOption normal, ChildcareOption? alternative, String? restingId})?
      plan(
    PlayerStatsPool pool,
    int courts,
    List<Session> history, {
    AutoCourtPolicy policy = AutoCourtPolicy.balance,
    Set<String> specifiedRestIds = const {},
  }) {
    final players = pool.active.filterAvailable().all;
    final byId = {for (final player in players) player.id: player};
    final pairs = <(String, String)>[];
    for (final player in players) {
      final partner = player.player.excludedPartnerId;
      if (partner != null &&
          player.id.compareTo(partner) < 0 &&
          byId[partner]?.player.excludedPartnerId == player.id) {
        pairs.add((player.id, partner));
      }
    }
    if (pairs.length < 2 || courts == 0) return null;

    final previous = history.lastOrNull?.childcarePlayerIds ?? const <String>{};
    final recent = history.reversed
        .take(_historyLength)
        .map((session) => session.childcarePlayerIds)
        .toList();
    final options = <ChildcareOption>[];
    var examined = 0;

    void evaluate(Set<String> ids) {
      if (examined >= _searchBudget) return;
      examined++;
      final recommendation = const AutoMatchTypeService().recommend(
        pool,
        courts,
        policy,
        forcedRestIds: ids,
      );
      if (recommendation == null) return;
      // 次の試合は、各夫婦のもう片方が育児担当になると仮定して見積もる。
      // 毎回その時点の参加者で計算し直すので、途中で顔ぶれが変わっても使える。
      final nextChildcare = {
        for (final (first, second) in pairs)
          if (!specifiedRestIds.contains(first) &&
              !specifiedRestIds.contains(second))
            ids.contains(first) ? second : first,
      };
      final next = const AutoMatchTypeService().recommend(
        _afterRound(
          pool,
          _withPartnersPlaying(pool, recommendation.playerIds, ids),
        ),
        courts,
        policy,
        forcedRestIds: nextChildcare,
      );
      final chosen = ids.toList();
      var repetition = 0;
      for (final round in recent) {
        for (var i = 0; i < chosen.length; i++) {
          if (!round.contains(chosen[i])) continue;
          for (var j = i + 1; j < chosen.length; j++) {
            if (round.contains(chosen[j])) repetition++;
          }
        }
      }
      options.add((
        childcareIds: ids,
        recommendation: recommendation,
        repetition: repetition,
        nextRestStreaks: next?.consecutiveRestStreaks ?? const [99],
        matchTypeChoices: min(
          _matchTypeChoices(pool, courts, policy, ids),
          _matchTypeChoices(pool, courts, policy, nextChildcare),
        ),
        genderGap: max(
          _genderGap(pool, courts, policy, ids),
          _genderGap(pool, courts, policy, nextChildcare),
        ),
      ));
    }

    final adjustablePairs = pairs
        .where(
          (pair) =>
              !specifiedRestIds.contains(pair.$1) &&
              !specifiedRestIds.contains(pair.$2),
        )
        .toList();
    final initial = [
      for (final (first, second) in adjustablePairs)
        previous.contains(first) ? second : first,
    ];
    final opposite = [
      for (var i = 0; i < adjustablePairs.length; i++)
        adjustablePairs[i].$1 == initial[i]
            ? adjustablePairs[i].$2
            : adjustablePairs[i].$1,
    ];
    // Always try rotating all pairs and then keeping one previous duty first.
    evaluate({...specifiedRestIds, ...initial});
    for (var i = 0;
        i < adjustablePairs.length && examined < _searchBudget;
        i++) {
      evaluate(
        {...specifiedRestIds, ...initial}
          ..remove(initial[i])
          ..add(opposite[i]),
      );
    }
    void explore(int start, Set<String> ids, int switches) {
      if (examined >= _searchBudget) return;
      if (switches >= 2) evaluate(ids);
      for (var i = start;
          i < adjustablePairs.length && examined < _searchBudget;
          i++) {
        explore(
          i + 1,
          {...ids}
            ..remove(initial[i])
            ..add(opposite[i]),
          switches + 1,
        );
      }
    }

    explore(0, {...specifiedRestIds, ...initial}, 0);
    if (options.isEmpty) return null;

    int compare(ChildcareOption a, ChildcareOption b) {
      final courts = b.recommendation.matchTypes.length.compareTo(
        a.recommendation.matchTypes.length,
      );
      if (courts != 0) return courts;
      final arrivals = b.recommendation.arrivalCount
          .compareTo(a.recommendation.arrivalCount);
      if (arrivals != 0) return arrivals;
      final rest = compareConsecutiveRestStreaks(
        a.recommendation.consecutiveRestStreaks,
        b.recommendation.consecutiveRestStreaks,
      );
      if (rest != 0) return rest;
      final nextRound = compareConsecutiveRestStreaks(
        a.nextRestStreaks,
        b.nextRestStreaks,
      );
      if (nextRound != 0) return nextRound;
      final choices = b.matchTypeChoices.compareTo(a.matchTypeChoices);
      if (choices != 0) return choices;
      final repeats = a.childcareIds
          .intersection(previous)
          .length
          .compareTo(b.childcareIds.intersection(previous).length);
      if (repeats != 0) return repeats;
      return a.repetition.compareTo(b.repetition);
    }

    final normal = options.reduce((a, b) => compare(a, b) <= 0 ? a : b);
    if (players.length > normal.recommendation.matchTypes.length * 4 * 2 ||
        previous.isEmpty) {
      return (normal: normal, alternative: null, restingId: null);
    }

    ChildcareOption? alternative;
    String? restingId;
    final normalIds = normal.recommendation.playerIds;
    for (final option in options) {
      if (option.recommendation.matchTypes.length !=
          normal.recommendation.matchTypes.length) {
        continue;
      }
      final repeated = option.childcareIds
          .intersection(previous)
          .difference(normal.childcareIds);
      if (repeated.length != 1 ||
          option.childcareIds.intersection(previous).length !=
              normal.childcareIds.intersection(previous).length + 1 ||
          normal.repetition - option.repetition < _minimumImprovement) {
        continue;
      }
      if (option.recommendation.arrivalCount <
          normal.recommendation.arrivalCount) {
        continue;
      }
      // 代案で夫婦の担当の組み合わせが変わり、男女どちらかに出場が偏る
      // 試合になるなら出さない。例えば男9・女10・3面で夫2人が担当になると
      // 男7・女10になり、次の試合は男9・女8になる。どちらの試合も人数比どおり
      // には組めず、男2・女10や男8・女4の試合が続いて平均出場回数が揺れる。
      // 「男女別」は1面ごとに男4人か女4人なので、偏りは試合ごとに交互に
      // 打ち消す前提で、ここでは比べない。
      if (policy != AutoCourtPolicy.genderSeparated &&
          option.genderGap > normal.genderGap + 1e-9) {
        continue;
      }
      // 代案のせいで、次の試合に知らせていない連続休みが増えるなら出さない。
      if (compareConsecutiveRestStreaks(
            option.nextRestStreaks,
            normal.nextRestStreaks,
          ) >
          0) {
        continue;
      }
      final nextIds = option.recommendation.playerIds;
      final newlyResting = normalIds
          .difference(nextIds)
          .where((id) => byId[id]!.stats.consecutiveRests > 0)
          .toSet();
      final id = repeated.single;
      if (newlyResting.length != 1 ||
          !newlyResting.contains(id) ||
          byId[id]!.stats.consecutiveRests != 1) {
        continue;
      }
      final equallyFreshWithoutExtraRest = options.any(
        (other) =>
            other.recommendation.matchTypes.length ==
                normal.recommendation.matchTypes.length &&
            other.repetition <= option.repetition &&
            other.childcareIds.intersection(previous).length <=
                normal.childcareIds.intersection(previous).length &&
            compareConsecutiveRestStreaks(
                  other.recommendation.consecutiveRestStreaks,
                  normal.recommendation.consecutiveRestStreaks,
                ) <=
                0,
      );
      if (equallyFreshWithoutExtraRest) continue;
      if (alternative == null || option.repetition < alternative.repetition) {
        alternative = option;
        restingId = id;
      }
    }
    return (normal: normal, alternative: alternative, restingId: restingId);
  }
}

/// [playing] が出場し、ほかの出場できる人が休んだあとの統計。
PlayerStatsPool _afterRound(PlayerStatsPool pool, Set<String> playing) {
  final available = {for (final p in pool.active.filterAvailable().all) p.id};
  PlayerWithStats project(PlayerWithStats p) {
    final stats = p.stats;
    if (!playing.contains(p.id) && !available.contains(p.id)) return p;
    final plays = playing.contains(p.id);
    return PlayerWithStats(
      // 一時休みは次の1試合だけなので、その次は出場できる。
      player:
          p.player.isMustRest ? p.player.copyWith(isMustRest: false) : p.player,
      stats: PlayerStats(
        totalMatches: stats.totalMatches + (plays ? 1 : 0),
        expectedAppearancesThousandths: stats.expectedAppearancesThousandths,
        awaitingArrival: stats.awaitingArrival,
        totalRests: stats.totalRests + (plays ? 0 : 1),
        typeCounts: stats.typeCounts,
        partnerCounts: stats.partnerCounts,
        opponentCounts: stats.opponentCounts,
        recentPartnerWeights: stats.recentPartnerWeights,
        restTogetherCounts: stats.restTogetherCounts,
        restedLastTime: !plays,
        sessionsSinceLastRest: plays ? stats.sessionsSinceLastRest + 1 : 0,
        consecutiveRests: plays ? 0 : stats.consecutiveRests + 1,
        lastMatchType: stats.lastMatchType,
      ),
    );
  }

  return PlayerStatsPool(
    [for (final p in pool.all) project(p)],
    previousMaleSelections: [
      ...pool.previousMaleSelections,
      {
        for (final p in pool.all)
          if (playing.contains(p.id) && p.player.gender == Gender.male) p.id,
      },
    ],
    previousFemaleSelections: [
      ...pool.previousFemaleSelections,
      {
        for (final p in pool.all)
          if (playing.contains(p.id) && p.player.gender == Gender.female) p.id,
      },
    ],
  );
}

/// 育児担当の相手は、次の試合で育児担当になる。種目の提案は相手を休ませることも
/// あるが、そのあとの休みの選び方（次の試合まで見る）で出場に回るので、
/// 見積もりでもそうしておく。相手と入れ替えるのは、同じ性別で、連続休みが
/// 相手より長くない（今の試合の休みが悪くならない）、夫婦の相手も休んでいない人。
Set<String> _withPartnersPlaying(
  PlayerStatsPool pool,
  Set<String> playerIds,
  Set<String> childcareIds,
) {
  final available = pool.active.filterAvailable().all;
  final byId = {for (final p in available) p.id: p};
  String? partnerOf(PlayerWithStats p) {
    final partner = byId[p.player.excludedPartnerId];
    return partner?.player.excludedPartnerId == p.id ? partner!.id : null;
  }

  final playing = {...playerIds};
  for (final id in childcareIds) {
    final carer = byId[id];
    if (carer == null) continue;
    final partner = byId[partnerOf(carer)];
    if (partner == null ||
        playing.contains(partner.id) ||
        childcareIds.contains(partner.id) ||
        partner.player.isMustRest) {
      continue;
    }
    final candidates = available
        .where((p) =>
            playing.contains(p.id) &&
            p.player.gender == partner.player.gender &&
            p.stats.consecutiveRests <= partner.stats.consecutiveRests &&
            (partnerOf(p) == null || playing.contains(partnerOf(p))))
        .toList()
      ..sort((a, b) {
        final rests = a.stats.consecutiveRests.compareTo(
          b.stats.consecutiveRests,
        );
        return rests != 0
            ? rests
            : b.stats.appearanceBalance.compareTo(a.stats.appearanceBalance);
      });
    if (candidates.isEmpty) continue;
    playing
      ..remove(candidates.first.id)
      ..add(partner.id);
  }
  return playing;
}

/// [childcareIds] が休むとき、[courts] 面すべてを方針どおりの種目で埋められる
/// 組み合わせ（男子・女子・混合ダブルスの面数の組）の数。男女問わずダブルスは
/// 方針に合わない予備なので数えない。
int _matchTypeChoices(
  PlayerStatsPool pool,
  int courts,
  AutoCourtPolicy policy,
  Set<String> childcareIds,
) {
  var men = 0;
  var women = 0;
  for (final p in pool.active.filterAvailable().all) {
    if (childcareIds.contains(p.id) || p.player.isMustRest) continue;
    if (p.player.gender == Gender.male) {
      men++;
    } else {
      women++;
    }
  }
  var choices = 0;
  for (var md = 0; md <= courts; md++) {
    for (var wd = 0; wd <= courts - md; wd++) {
      final xd = courts - md - wd;
      if (policy == AutoCourtPolicy.mix && (md != 0 || wd != 0) ||
          policy == AutoCourtPolicy.genderSeparated && xd != 0) {
        continue;
      }
      if (men >= md * 4 + xd * 2 && women >= wd * 4 + xd * 2) choices++;
    }
  }
  return choices;
}

/// 育児担当を除いた男女で全コートを組むとき、出場する男性の人数が
/// 男女の人数比どおりの人数から最小でいくつずれるか。組めなければ大きな値。
double _genderGap(
  PlayerStatsPool pool,
  int courts,
  AutoCourtPolicy policy,
  Set<String> childcareIds,
) {
  var men = 0;
  var women = 0;
  for (final p in pool.active.filterAvailable().all) {
    if (childcareIds.contains(p.id) || p.player.isMustRest) continue;
    if (p.player.gender == Gender.male) {
      men++;
    } else {
      women++;
    }
  }
  if (men + women == 0) return 0;
  final target = courts * 4 * men / (men + women);
  var best = double.infinity;
  for (var md = 0; md <= courts; md++) {
    for (var wd = 0; wd <= courts - md; wd++) {
      final xd = courts - md - wd;
      if (policy == AutoCourtPolicy.mix && (md != 0 || wd != 0) ||
          policy == AutoCourtPolicy.genderSeparated && xd != 0) {
        continue;
      }
      final playingMen = md * 4 + xd * 2;
      if (men >= playingMen && women >= wd * 4 + xd * 2) {
        best = min(best, (playingMen - target).abs());
      }
    }
  }
  return best;
}
