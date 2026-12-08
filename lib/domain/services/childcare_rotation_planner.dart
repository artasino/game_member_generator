import '../entities/court_settings.dart';
import '../entities/player_stats_pool.dart';
import '../entities/session.dart';
import 'auto_match_type_service.dart';
import 'rest_rotation_planner.dart';

typedef ChildcareOption = ({
  Set<String> childcareIds,
  AutoMatchRecommendation recommendation,
  int repetition,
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
