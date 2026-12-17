import 'dart:convert';

import 'package:collection/collection.dart';

import '../entities/court_settings.dart';
import '../entities/player_stats_pool.dart';
import '../entities/session.dart';
import 'auto_court_assignment_preview.dart';
import 'auto_match_type_service.dart';
import 'childcare_rotation_planner.dart';
import 'match_alternative.dart';
import 'match_rotation_service.dart';

export 'match_alternative.dart' show MatchAlternativeKind;

class ApprovedRestUnavailable implements Exception {
  final String reason;

  const ApprovedRestUnavailable(this.reason);
}

typedef MatchGenerationPlan = ({
  MatchGenerationOption normal,
  MatchAlternative? alternative,
  String? declinedRotationConfiguration,
});

/// Builds playable options without prompting the operator or saving a session.
class MatchGenerationPlanner {
  MatchGenerationPlanner(GenerateMatchSession generateMatchSession)
      : _rotation = MatchRotationService(generateMatchSession);

  final MatchRotationService _rotation;
  final _matchTypes = const AutoMatchTypeService();
  final _childcare = const ChildcareRotationPlanner();
  final _assignmentPreview = AutoCourtAssignmentPreview();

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
    return _assignmentPreview.recommend(
      pool,
      history,
      courts,
      policy,
      forcedRestIds: plan?.normal.childcareIds ?? specifiedRestIds,
      specifiedRestIds: specifiedRestIds,
    );
  }

  Set<String>? _selectedPlayers(
    CourtSettings settings,
    PlayerStatsPool pool,
    AutoMatchRecommendation? recommendation, {
    Set<String> forcedRestIds = const {},
  }) {
    if (recommendation != null &&
        const SetEquality<String>()
            .equals(recommendation.forcedRestIds, forcedRestIds) &&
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

  /// 「この試合を作り直す」。種目と休む側は操作した人の指定のまま、
  /// 出る人は通常の生成と同じく、回数の少ない人を優先して次の試合の
  /// 連続休みまで見て選ぶ。指定した休む側はその試合の育児担当として残す。
  Future<MatchGenerationOption> recalculate(
    CourtSettings settings,
    PlayerStatsPool pool, {
    AutoMatchRecommendation? recommendation,
    Set<String> specifiedRestIds = const {},
    Set<String> approvedRestIds = const {},
  }) async {
    final forcedRestIds = {...specifiedRestIds, ...approvedRestIds};
    try {
      final rotation = await _rotation.plan(
        matchTypes: settings.matchTypes,
        playerStats: pool,
        preferredPlayerIds: _selectedPlayers(
          settings,
          pool,
          recommendation,
          forcedRestIds: forcedRestIds,
        ),
        forcedRestIds: forcedRestIds,
        compareGendersSeparately: settings.isAutoRecommendMode,
        offerException: false,
      );
      return (
        settings: settings,
        result: rotation.normal,
        childcareIds: specifiedRestIds,
      );
    } on StateError catch (error) {
      if (approvedRestIds.isEmpty) rethrow;
      throw ApprovedRestUnavailable(error.message);
    }
  }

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
    final forcedRestIds = suggested?.childcareIds ?? specifiedRestIds;
    final currentRecommendation = recommendation != null &&
            recommendation.matches(pool, settings.matchTypes) &&
            const SetEquality<String>().equals(
              recommendation.forcedRestIds,
              forcedRestIds,
            )
        ? recommendation
        : null;
    final automaticRecommendation = suggested == null
        ? currentRecommendation
        : currentRecommendation ??
            _assignmentPreview.recommend(
              pool,
              history,
              settings.matchTypes.length,
              settings.autoCourtPolicy,
              forcedRestIds: forcedRestIds,
              specifiedRestIds: specifiedRestIds,
            ) ??
            suggested.recommendation;
    final normalSettings = suggested == null
        ? settings
        : settings.copyWith(
            matchTypes: automaticRecommendation?.matchTypes ??
                suggested.recommendation.matchTypes,
          );
    // 手動で選んだ休む側も育児担当として残し、次の試合で交代できるようにする。
    final childcareIds = forcedRestIds;
    final configuration =
        _rotationConfiguration(pool, normalSettings, forcedRestIds);
    final declined = declinedRotationConfiguration == configuration;

    final previousExtraRests = <String, int>{};
    if (!declined && offerRotationAlternative) {
      for (final session in history) {
        for (final id in session.approvedRestIds) {
          if (session.restingPlayers.any((player) => player.id == id)) {
            previousExtraRests.update(id, (count) => count + 1,
                ifAbsent: () => 1);
          }
        }
      }
    }
    final rotation = await _rotation.plan(
      previousExtraRests: previousExtraRests,
      preferredPlayerIds: _selectedPlayers(
        normalSettings,
        pool,
        automaticRecommendation ?? recommendation,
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
    if (offerChildcareAlternative) {
      final alternative = await buildChildcareAlternative(
        normal: normal,
        pool: pool,
        candidate: childcare?.alternative,
        restingId: childcare?.restingId,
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
            pool: pool,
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
