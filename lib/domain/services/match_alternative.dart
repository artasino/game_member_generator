import '../algorithm/penalty_weights.dart';
import 'package:collection/collection.dart';

import '../algorithm/game_evaluator.dart';
import '../entities/court_settings.dart';
import '../entities/game.dart';
import '../entities/match_type.dart';
import '../entities/player_stats_pool.dart';
import 'childcare_rotation_planner.dart';
import 'court_balance.dart';
import 'match_making_service.dart';
import 'rotation_history.dart';

typedef MatchGenerationOption = ({
  CourtSettings settings,
  MatchGenerationResult result,
  Set<String> childcareIds,
});

typedef AdditionalRest = ({String playerId, String name, int rounds});

enum MatchAlternativeKind { childcare, rotation }

typedef MatchAlternative = ({
  MatchGenerationOption option,
  MatchAlternativeKind kind,
  List<AdditionalRest> additionalRests,
});

/// 育児担当を入れ替えた試合を、通常の案と同じ休みの選び方で組む。
typedef ArrangeChildcareRound = Future<MatchGenerationResult> Function({
  required List<MatchType> matchTypes,
  required Set<String> preferredPlayerIds,
  required Set<String> childcareIds,
});

/// 育児担当の入れ替え案を出すのに必要な、ペアの重なりの減り方（回数の合計）。
const minimumPartnerRepeatReduction = 2;

/// [games] で組むペアが、これまでに組んだ回数の合計。固定ペアは毎回組むので数えない。
int partnerRepeatCount(Iterable<Game> games, PlayerStatsPool pool) {
  final byId = {for (final p in pool.all) p.id: p};
  var total = 0;
  for (final game in games) {
    for (final team in [game.teamA, game.teamB]) {
      final a = team.player1;
      final b = team.player2;
      if (a.mixedPartnerId == b.id ||
          a.sameGenderPartnerId == b.id ||
          b.mixedPartnerId == a.id ||
          b.sameGenderPartnerId == a.id) {
        continue;
      }
      total += byId[a.id]?.stats.partnerCounts[b.id] ?? 0;
    }
  }
  return total;
}

Set<String> _playingIds(Iterable<Game> games) => {
      for (final game in games)
        for (final team in [game.teamA, game.teamB]) ...[
          team.player1.id,
          team.player2.id,
        ],
    };

/// 固定ペアの呼び寄せ後のコートを使い、通常案との差を評価する。
({
  List<AdditionalRest> additionalRests,
  bool rosterChanged,
  int partnerRepeatReduction,
  double courtPenaltyReduction,
  int rosterRepeatReduction,
  double balanceReduction,
}) _compareAlternative(
  MatchGenerationOption normal,
  MatchGenerationResult alternative,
  PlayerStatsPool pool,
) {
  final normalIds = _playingIds(normal.result.games);
  final alternativeIds = _playingIds(alternative.games);
  final available = pool.active.filterAvailable().all;
  final byId = {for (final player in pool.all) player.id: player};
  final additionalRests = [
    for (final player in available)
      if (player.stats.consecutiveRests > 0 &&
          normalIds.contains(player.id) &&
          !alternativeIds.contains(player.id))
        (
          playerId: player.id,
          name: player.name,
          rounds: player.stats.consecutiveRests + 1,
        ),
  ];
  final balance = CourtBalance(available);
  final evaluator = GameEvaluator();
  double diversityPenalty(Iterable<Game> games) => games.fold(
        0.0,
        (sum, game) =>
            sum + evaluator.calculateGameDiversityPenalty(game, byId),
      );

  final candidates =
      available.where((p) => !normal.childcareIds.contains(p.id)).length;
  final history = RotationHistory(
    pool: pool,
    available: available,
    forcedRestIds: normal.childcareIds,
    slots: normalIds.length,
    window: normalIds.isEmpty ? 0 : (candidates / normalIds.length).ceil() + 1,
    byGender: normal.settings.isAutoRecommendMode,
  );
  return (
    additionalRests: additionalRests,
    rosterChanged:
        !const SetEquality<String>().equals(normalIds, alternativeIds),
    partnerRepeatReduction: partnerRepeatCount(normal.result.games, pool) -
        partnerRepeatCount(alternative.games, pool),
    courtPenaltyReduction: diversityPenalty(normal.result.games) -
        diversityPenalty(alternative.games),
    rosterRepeatReduction:
        history.repetitions(normalIds) - history.repetitions(alternativeIds),
    balanceReduction: balance.cost(normal.result.games, byId) -
        balance.cost(alternative.games, byId),
  );
}

/// Builds the proposal only if changing childcare adds one consecutive rest
/// and makes the pairs clearly fresher.
Future<MatchAlternative?> buildChildcareAlternative({
  required MatchGenerationOption normal,
  required PlayerStatsPool pool,
  required ChildcareOption? candidate,
  required String? restingId,
  required ArrangeChildcareRound arrange,
}) async {
  if (candidate == null || restingId == null) return null;

  final settings =
      normal.settings.copyWith(matchTypes: candidate.recommendation.matchTypes);
  // 種目の提案が選んだ顔ぶれをそのまま使うと、次の試合を見ずに休む人が決まり、
  // 育児担当の相手まで休んで次の試合でどちらかがまた休むことがある。
  final result = await arrange(
    matchTypes: settings.matchTypes,
    preferredPlayerIds: candidate.recommendation.playerIds,
    childcareIds: candidate.childcareIds,
  );
  final quality = _compareAlternative(normal, result, pool);
  final extraRests = quality.additionalRests;
  if (extraRests.length != 1 ||
      extraRests.single.playerId != restingId ||
      extraRests.single.rounds != 2) {
    return null;
  }
  // 1人を連続で休ませる代わりに、試合が新しくなる（同じペアが減る）ときだけ出す。
  // 親の組み合わせの偏りだけで出すと、ペアがほとんど変わらない案まで毎回出る。
  if (quality.partnerRepeatReduction < minimumPartnerRepeatReduction) {
    return null;
  }

  return (
    option: (
      settings: settings,
      result: result,
      childcareIds: candidate.childcareIds
    ),
    kind: MatchAlternativeKind.childcare,
    additionalRests: extraRests,
  );
}

/// Converts an eligible rotation result into an option for the operator.
MatchAlternative? buildRotationAlternative({
  required MatchGenerationOption normal,
  required MatchGenerationResult? generated,
  required PlayerStatsPool pool,
}) {
  if (generated == null) return null;
  final quality = _compareAlternative(normal, generated, pool);
  if (quality.additionalRests.isEmpty ||
      !quality.rosterChanged ||
      !(quality.balanceReduction >= quality.additionalRests.length ||
          quality.courtPenaltyReduction >=
              PenaltyWeights.opponentRepeat * quality.additionalRests.length ||
          (quality.rosterRepeatReduction > 0 &&
              quality.balanceReduction >= 0))) {
    return null;
  }

  return (
    option: (
      settings: normal.settings,
      result: generated,
      childcareIds: normal.childcareIds,
    ),
    kind: MatchAlternativeKind.rotation,
    additionalRests: quality.additionalRests,
  );
}
