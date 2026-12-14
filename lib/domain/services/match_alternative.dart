import '../entities/court_settings.dart';
import '../entities/game.dart';
import '../entities/match_type.dart';
import '../entities/player_stats_pool.dart';
import '../entities/player_with_stats.dart';
import 'childcare_rotation_planner.dart';
import 'match_making_service.dart';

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

/// 各種の別案で共通の確認内容。固定ペアの呼び寄せ後の実際のコートから判定する。
List<AdditionalRest> additionalRestsFor(
  MatchGenerationResult result,
  Iterable<PlayerWithStats> playingAfterRest,
) {
  final playing = {
    for (final game in result.games)
      for (final team in [game.teamA, game.teamB]) ...[
        team.player1.id,
        team.player2.id
      ],
  };
  return [
    for (final player in playingAfterRest)
      if (!playing.contains(player.id))
        (
          playerId: player.id,
          name: player.name,
          rounds: player.stats.consecutiveRests + 1
        ),
  ];
}

/// Builds the proposal only if changing childcare adds one consecutive rest
/// and makes the pairs clearly fresher.
Future<MatchAlternative?> buildChildcareAlternative({
  required MatchGenerationOption normal,
  required PlayerStatsPool pool,
  required ChildcareOption? candidate,
  required String? restingId,
  required Iterable<PlayerWithStats> playersWithRestStreak,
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
  final extraRests = additionalRestsFor(result, playersWithRestStreak);
  if (extraRests.length != 1 ||
      extraRests.single.playerId != restingId ||
      extraRests.single.rounds != 2) {
    return null;
  }
  // 1人を連続で休ませる代わりに、試合が新しくなる（同じペアが減る）ときだけ出す。
  // 親の組み合わせの偏りだけで出すと、ペアがほとんど変わらない案まで毎回出る。
  if (partnerRepeatCount(normal.result.games, pool) -
          partnerRepeatCount(result.games, pool) <
      minimumPartnerRepeatReduction) {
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
  required Iterable<PlayerWithStats> playersWithRestStreak,
}) {
  if (generated == null) return null;
  final extraRests = additionalRestsFor(generated, playersWithRestStreak);
  if (extraRests.isEmpty) return null;

  return (
    option: (
      settings: normal.settings,
      result: generated,
      childcareIds: normal.childcareIds,
    ),
    kind: MatchAlternativeKind.rotation,
    additionalRests: extraRests,
  );
}
