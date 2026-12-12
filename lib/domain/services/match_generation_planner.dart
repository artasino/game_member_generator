import 'dart:convert';

import '../entities/court_settings.dart';
import '../entities/player_stats_pool.dart';
import '../entities/session.dart';
import 'auto_match_type_service.dart';
import 'childcare_rotation_planner.dart';
import 'match_alternative.dart';
import 'match_making_service.dart';
import 'match_rotation_service.dart';

export 'match_alternative.dart' show MatchAlternativeKind;

typedef MatchGenerationPlan = ({
  MatchGenerationOption normal,
  MatchAlternative? alternative,
  String? declinedRotationConfiguration,
});

/// Builds playable options without prompting the operator or saving a session.
class MatchGenerationPlanner {
  MatchGenerationPlanner(this._generateMatchSession)
      : _rotation = MatchRotationService(_generateMatchSession);

  final GenerateMatchSession _generateMatchSession;
  final MatchRotationService _rotation;
  final _matchTypes = const AutoMatchTypeService();
  final _childcare = const ChildcareRotationPlanner();

  AutoMatchRecommendation? recommendAutoCourts(
    PlayerStatsPool pool,
    List<Session> history,
    int courts,
    AutoCourtPolicy policy, {
    Set<String> specifiedRestIds = const {},
  }) {
    final plan = _childcare.plan(
      pool,
      courts,
      history,
      policy: policy,
      specifiedRestIds: specifiedRestIds,
    );
    if (plan != null) return plan.normal.recommendation;
    return _matchTypes.recommend(
      pool,
      courts,
      policy,
      forcedRestIds: specifiedRestIds,
    );
  }

  Set<String>? _selectedPlayers(
    CourtSettings settings,
    PlayerStatsPool pool,
    AutoMatchRecommendation? recommendation, {
    Set<String> forcedRestIds = const {},
  }) {
    if (recommendation != null &&
        recommendation.forcedRestIds.containsAll(forcedRestIds) &&
        recommendation.matches(pool, settings.matchTypes)) {
      return recommendation.playerIds;
    }
    final hasNewArrivals = pool.active.filterAvailable().all.any(
          (p) => p.stats.firstArrivalRound,
        );
    if (!settings.isAutoRecommendMode &&
        forcedRestIds.isEmpty &&
        !hasNewArrivals) {
      return null;
    }
    final ids = _matchTypes
        .evaluate(pool, settings.matchTypes, forcedRestIds: forcedRestIds)
        ?.playerIds;
    if (ids == null) {
      throw StateError('現在の出場条件で試合を作成できません。');
    }
    return ids;
  }

  Future<MatchGenerationResult> recalculate(
    CourtSettings settings,
    PlayerStatsPool pool, {
    AutoMatchRecommendation? recommendation,
    Set<String> specifiedRestIds = const {},
  }) =>
      _generateMatchSession(
        matchTypes: settings.matchTypes,
        playerStats: pool,
        selectedPlayerIds: _selectedPlayers(
          settings,
          pool,
          recommendation,
          forcedRestIds: specifiedRestIds,
        ),
      );

  Future<MatchGenerationPlan?> plan({
    required CourtSettings settings,
    required PlayerStatsPool pool,
    required List<Session> history,
    required bool Function() isCurrent,
    AutoMatchRecommendation? recommendation,
    Set<String> specifiedRestIds = const {},
    String? declinedRotationConfiguration,
    bool offerRotationAlternative = false,
    bool offerChildcareAlternative = false,
  }) async {
    final childcare = settings.isAutoRecommendMode &&
            (recommendation == null ||
                recommendation.forcedRestIds
                    .difference(specifiedRestIds)
                    .isNotEmpty)
        ? _childcare.plan(
            pool,
            settings.matchTypes.length,
            history,
            policy: settings.autoCourtPolicy,
            specifiedRestIds: specifiedRestIds,
          )
        : null;
    final suggested = childcare?.normal;
    final normalSettings = suggested == null
        ? settings
        : settings.copyWith(matchTypes: suggested.recommendation.matchTypes);
    final forcedRestIds = suggested?.childcareIds ?? specifiedRestIds;
    final childcareIds =
        settings.isAutoRecommendMode ? forcedRestIds : const <String>{};
    final activePlayers = pool.active.filterAvailable().all;
    final configuration =
        _rotationConfiguration(pool, normalSettings, forcedRestIds);
    final declined = declinedRotationConfiguration == configuration;

    final rotation = await _rotation.plan(
      preferredPlayerIds: suggested?.recommendation.playerIds ??
          _selectedPlayers(
            normalSettings,
            pool,
            recommendation,
            forcedRestIds: forcedRestIds,
          ),
      matchTypes: normalSettings.matchTypes,
      playerStats: pool,
      forcedRestIds: forcedRestIds,
      compareGendersSeparately: settings.isAutoRecommendMode,
      offerException: !declined && offerRotationAlternative,
    );
    if (!isCurrent()) return null;

    final normal = (
      settings: normalSettings,
      result: rotation.normal,
      childcareIds: childcareIds,
    );
    final normalRestingIds =
        normal.result.restingPlayers.map((player) => player.id).toSet();

    final playersWithRestStreak = activePlayers.where(
      (player) =>
          player.stats.consecutiveRests > 0 &&
          !normalRestingIds.contains(player.id),
    );

    if (offerChildcareAlternative) {
      final alternative = await buildChildcareAlternative(
        normal: normal,
        pool: pool,
        candidate: childcare?.alternative,
        restingId: childcare?.restingId,
        playersWithRestStreak: playersWithRestStreak,
        arrange: ({
          required matchTypes,
          required preferredPlayerIds,
          required childcareIds,
        }) async =>
            (await _rotation.plan(
          matchTypes: matchTypes,
          playerStats: pool,
          preferredPlayerIds: preferredPlayerIds,
          forcedRestIds: childcareIds,
          compareGendersSeparately: true,
          offerException: false,
        ))
                .normal,
      );
      if (!isCurrent()) return null;
      if (alternative != null) {
        return (
          normal: normal,
          alternative: alternative,
          declinedRotationConfiguration: null,
        );
      }
    }

    final rotationAlternative = offerRotationAlternative
        ? buildRotationAlternative(
            normal: normal,
            generated: rotation.alternative,
            selection: rotation.exception,
            playersWithRestStreak: playersWithRestStreak,
          )
        : null;
    return (
      normal: normal,
      alternative: rotationAlternative,
      declinedRotationConfiguration:
          declined || rotationAlternative != null ? configuration : null,
    );
  }

  String _rotationConfiguration(
    PlayerStatsPool pool,
    CourtSettings settings,
    Set<String> forcedRestIds,
  ) {
    final players = pool.active.filterAvailable().all.toList()
      ..sort((a, b) => a.id.compareTo(b.id));
    return jsonEncode([
      for (final player in players)
        [
          player.id,
          player.player.gender.index,
          player.player.excludedPartnerId
        ],
      if (forcedRestIds.isNotEmpty) forcedRestIds.toList()..sort(),
      settings.matchTypes.map((type) => type.index).toList()..sort(),
    ]);
  }
}
