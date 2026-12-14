import 'dart:math';

import '../algorithm/group_history.dart';
import '../entities/court_settings.dart';
import '../entities/gender.dart';
import '../entities/player_stats.dart';
import '../entities/player_stats_pool.dart';
import '../entities/player_with_stats.dart';
import '../entities/session.dart';
import 'attendance_quality.dart';
import 'auto_match_type_service.dart';

typedef ChildcareOption = ({
  Set<String> childcareIds,
  AutoMatchRecommendation recommendation,
  int repetition,
  int recentRepetition,

  /// 各夫婦のもう片方が育児担当になる次の試合で、連続して休む人の休み回数。
  List<int> nextRestStreaks,

  /// この試合と次の試合のうち、組める種目の組み合わせが少ない方の数。
  /// 例えば男9人で夫2人が担当になると男7人になり、男子ダブルス2面が組めない。
  int matchTypeChoices,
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

    final recent = history.reversed
        .take(_historyLength)
        .map((session) => session.childcarePlayerIds)
        .toList();
    // 夫婦ごとに、直近で育児担当だった方。直前の試合に記録がない夫婦
    // （休む側を指定せずに作り直した、夫婦の片方が来ていなかったなど）も、
    // さかのぼって交代の順番を引き継ぐ。
    final previous = {
      for (final (first, second) in pairs)
        if (recent
                .where((ids) => ids.contains(first) || ids.contains(second))
                .firstOrNull
            case final ids?)
          ids.contains(first) ? first : second,
    };
    // 一方だけが実際に担当した回を、2人で分けられる機会として集計する。
    final dutyBalance = <String, int>{};
    for (final (a, b) in pairs) {
      var difference = 0;
      for (final round in history) {
        final ids = round.childcarePlayerIds;
        if (ids.contains(a) == ids.contains(b)) continue;
        difference += ids.contains(a) ? 1 : -1;
      }
      dutyBalance[a] = difference;
      dutyBalance[b] = -difference;
    }
    int dutyCost(Set<String> ids) =>
        ids.fold(0, (total, id) => total + (dutyBalance[id] ?? 0));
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
      // 担当者の組数で定めた提案閾値は回数のまま維持する。
      final repetition = GroupHistory.pairRepetitions(ids, recent);
      options.add((
        childcareIds: ids,
        recommendation: recommendation,
        repetition: repetition.count,
        recentRepetition: repetition.recentBonus,
        nextRestStreaks: next?.consecutiveRestStreaks ?? const [99],
        matchTypeChoices: min(
          _matchTypeChoices(pool, courts, policy, ids),
          _matchTypeChoices(pool, courts, policy, nextChildcare),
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

    int compareRepetition(ChildcareOption a, ChildcareOption b) {
      final raw = a.repetition.compareTo(b.repetition);
      if (raw != 0) return raw;
      final recency = a.recentRepetition.compareTo(b.recentRepetition);
      if (recency != 0) return recency;
      return dutyCost(a.childcareIds).compareTo(dutyCost(b.childcareIds));
    }

    int compare(ChildcareOption a, ChildcareOption b) {
      final courts = b.recommendation.matchTypes.length.compareTo(
        a.recommendation.matchTypes.length,
      );
      if (courts != 0) return courts;
      final priority = AttendanceQuality.compare(
        arrivals: a.recommendation.arrivalCount,
        otherArrivals: b.recommendation.arrivalCount,
        rests: a.recommendation.consecutiveRestStreaks,
        otherRests: b.recommendation.consecutiveRestStreaks,
      );
      if (priority != 0) return priority;
      final nextRound = AttendanceQuality.longestFirst(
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
      return compareRepetition(a, b);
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
      // 代案のせいで、次の試合に知らせていない連続休みが増えるなら出さない。
      if (AttendanceQuality.longestFirst(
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
            AttendanceQuality.longestFirst(
                  other.recommendation.consecutiveRestStreaks,
                  normal.recommendation.consecutiveRestStreaks,
                ) <=
                0,
      );
      if (equallyFreshWithoutExtraRest) continue;
      if (alternative == null || compareRepetition(option, alternative) < 0) {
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
        expectedMixed: stats.expectedMixed,
        quartetWeights: stats.quartetWeights,
        partnerCounts: stats.partnerCounts,
        opponentCounts: stats.opponentCounts,
        recentPartnerWeights: stats.recentPartnerWeights,
        restTogetherCounts: stats.restTogetherCounts,
        recentOpponentWeights: stats.recentOpponentWeights,
        recentRestTogetherWeights: stats.recentRestTogetherWeights,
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
      ..sort((a, b) => AttendanceQuality.nextPlayer(b, a));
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
      if (!policy.allows(md: md, wd: wd, xd: xd)) {
        continue;
      }
      if (men >= md * 4 + xd * 2 && women >= wd * 4 + xd * 2) choices++;
    }
  }
  return choices;
}
