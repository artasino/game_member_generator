import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/domain/algorithm/balanced_match_algorithm.dart';
import 'package:game_member_generator/domain/algorithm/court_assignment/stochastic_court_assignment_algorithm.dart';
import 'package:game_member_generator/domain/algorithm/game_evaluator.dart';
import 'package:game_member_generator/domain/entities/court_settings.dart';
import 'package:game_member_generator/domain/entities/game.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/match_type.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/domain/entities/session.dart';
import 'package:game_member_generator/domain/entities/team.dart';
import 'package:game_member_generator/domain/services/match_making_service.dart';
import 'package:game_member_generator/presentation/notifiers/session_notifier.dart';
import 'package:game_member_generator/presentation/widgets/match_history_widgets.dart';

import '../../session_notifier_test.dart'
    show
        FixedMatchAlgorithm,
        MockCourtSettingsRepository,
        MockPlayerRepository,
        MockSessionHistoryRepository;

/// 選んだコートの一覧の中の、形式の略語。
Finder selectedCourt(String label) => find.descendant(
      of: find.byKey(const ValueKey('selected-courts')),
      matching: find.text(label),
    );

void main() {
  testWidgets('switching the resting partner changes the available match type',
      (tester) async {
    final players = MockPlayerRepository()
      ..players = [
        for (final gender in Gender.values)
          for (var i = 0; i < 4; i++)
            Player(
              id: '${gender.name}$i',
              name: '${gender == Gender.male ? '男性' : '女性'}$i',
              yomigana: '',
              gender: gender,
              excludedPartnerId: i != 0
                  ? null
                  : gender == Gender.male
                      ? 'female0'
                      : 'male0',
            ),
      ];
    final history = MockSessionHistoryRepository();
    final evaluator = GameEvaluator();
    final notifier = SessionNotifier(
      playerRepository: players,
      sessionRepository: history,
      courtSettingsRepository: MockCourtSettingsRepository()
        ..settings = const CourtSettings([]),
      matchMakingService: MatchMakingService(
        BalancedMatchAlgorithm(
          courtAssignmentAlgorithm:
              StochasticCourtAssignmentAlgorithm(gameEvaluator: evaluator),
        ),
        players,
      ),
    );
    addTearDown(notifier.dispose);
    MatchSettingsSelection? selection;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              selection = await showDialog<MatchSettingsSelection>(
                context: context,
                builder: (_) => MatchSettingsDialog(
                  notifier: notifier,
                  isRecalc: false,
                ),
              );
            },
            child: const Text('種目設定'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('種目設定'));
    await tester.pumpAndSettle();

    Future<void> choose(String label) async {
      await tester.tap(find.textContaining(RegExp('休む側を選ぶ|同時出場制限による選外候補')));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('適用'));
      await tester.pumpAndSettle();
    }

    OutlinedButton chip(String label) =>
        tester.widget(find.byKey(ValueKey('add-court-$label')));
    expect(find.text('試合の設定'), findsOneWidget);

    await choose('男性0が休む');
    expect(chip('MD').onPressed, isNull);
    expect(chip('WD').onPressed, isNotNull);

    await choose('女性0が休む');
    expect(chip('MD').onPressed, isNotNull);
    expect(chip('WD').onPressed, isNull);
    await tester.tap(find.byKey(const ValueKey('add-court-MD')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('スタート'));
    await tester.pumpAndSettle();
    expect(selection!.specifiedRestIds, {'female0'});
    expect(selection!.settings.matchTypes, [MatchType.maleDoubles]);

    await tester.runAsync(() async {
      await notifier.generateSessionWithSettings(
        selection!.settings,
        specifiedRestIds: selection!.specifiedRestIds,
      );
    });
    expect(history.sessions.single.restingPlayers.map((p) => p.id),
        contains('female0'));
    expect(
        history.sessions.single.games.single.teamA.player1.gender, Gender.male);

    await tester.runAsync(() async {
      await notifier.recalculateSession(
        history.sessions.single.index,
        const CourtSettings([MatchType.femaleDoubles]),
        specifiedRestIds: {'male0'},
      );
    });
    expect(history.sessions.single.games.single.type, MatchType.femaleDoubles);
    expect(history.sessions.single.restingPlayers.map((p) => p.id),
        contains('male0'));
  });

  testWidgets('automatic mode recalculates after pinning and resetting a rest',
      (tester) async {
    final players = MockPlayerRepository()
      ..players = [
        for (var i = 0; i < 4; i++)
          Player(
              id: 'm$i',
              name: '男性$i',
              yomigana: '',
              gender: Gender.male,
              excludedPartnerId: i == 0 ? 'f0' : null),
        const Player(
            id: 'f0',
            name: '女性0',
            yomigana: '',
            gender: Gender.female,
            excludedPartnerId: 'm0'),
      ];
    final notifier = SessionNotifier(
      playerRepository: players,
      sessionRepository: MockSessionHistoryRepository(),
      courtSettingsRepository: MockCourtSettingsRepository()
        ..settings = const CourtSettings(
          [MatchType.maleDoubles],
          autoCourtCount: 1,
          autoCourtPolicy: AutoCourtPolicy.genderSeparated,
          isAutoRecommendMode: true,
        ),
      matchMakingService: MatchMakingService(FixedMatchAlgorithm(), players),
    );
    addTearDown(notifier.dispose);
    await tester.pumpWidget(MaterialApp(
      home: MatchSettingsDialog(notifier: notifier, isRecalc: false),
    ));
    await tester.pumpAndSettle();

    final reset = find.widgetWithText(TextButton, '休憩指定をリセット');
    final summary = find.textContaining('同時出場制限による選外候補');
    expect(reset, findsNothing);
    expect(find.byType(DropdownButton<String>), findsNothing);
    expect(selectedCourt('MD'), findsOneWidget);

    await tester.tap(summary);
    await tester.pumpAndSettle();
    expect(tester.widget<TextButton>(reset).onPressed, isNull);
    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('男性0が休む').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('適用'));
    await tester.pumpAndSettle();

    expect(selectedCourt('MD'), findsNothing);
    expect(selectedCourt('FD'), findsOneWidget);
    expect(tester.widget<Text>(summary).data, endsWith('男性0'));
    await tester.tap(summary);
    await tester.pumpAndSettle();
    expect(tester.widget<TextButton>(reset).onPressed, isNotNull);
    await tester.tap(reset);
    await tester.pumpAndSettle();
    await tester.tap(find.text('適用'));
    await tester.pumpAndSettle();

    expect(selectedCourt('MD'), findsOneWidget);
    expect(selectedCourt('FD'), findsNothing);
    expect(reset, findsNothing);
  });

  testWidgets('manual MD and FD show only the restricted player left out',
      (tester) async {
    final men = List.generate(
      4,
      (i) => Player(
        id: 'm$i',
        name: '男性$i',
        yomigana: '',
        gender: Gender.male,
        excludedPartnerId: i == 0 ? 'f0' : null,
      ),
    );
    final women = List.generate(
      5,
      (i) => Player(
        id: 'f$i',
        name: '女性$i',
        yomigana: '',
        gender: Gender.female,
        excludedPartnerId: i == 0 ? 'm0' : null,
      ),
    );
    final players = MockPlayerRepository()..players = [...men, ...women];
    final settings = MockCourtSettingsRepository()
      ..settings = const CourtSettings([
        MatchType.maleDoubles,
        MatchType.fixedDoubles,
      ]);
    final history = MockSessionHistoryRepository()
      ..sessions.add(Session(
        1,
        [
          Game(MatchType.maleDoubles, Team(men[0], men[1]),
              Team(men[2], men[3])),
        ],
        restingPlayers: women,
      ));
    final notifier = SessionNotifier(
      playerRepository: players,
      sessionRepository: history,
      courtSettingsRepository: settings,
      matchMakingService: MatchMakingService(FixedMatchAlgorithm(), players),
    );
    addTearDown(notifier.dispose);

    await tester.pumpWidget(MaterialApp(
      home: MatchSettingsDialog(notifier: notifier, isRecalc: false),
    ));
    await tester.pumpAndSettle();

    final warning = find.textContaining('同時出場制限による選外候補');
    expect(warning, findsOneWidget);
    expect(tester.widget<Text>(warning).data, '同時出場制限による選外候補:\n女性0');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a feasible alternative can be applied and started',
      (tester) async {
    final players = MockPlayerRepository()
      ..players = [
        for (var i = 0; i < 4; i++)
          Player(
            id: '$i',
            name: '選手$i',
            yomigana: '',
            gender: i == 3 ? Gender.female : Gender.male,
          ),
      ];
    final history = MockSessionHistoryRepository();
    final notifier = SessionNotifier(
      playerRepository: players,
      sessionRepository: history,
      courtSettingsRepository: MockCourtSettingsRepository()
        ..settings = const CourtSettings([MatchType.maleDoubles]),
      matchMakingService: MatchMakingService(
        BalancedMatchAlgorithm(
          courtAssignmentAlgorithm: StochasticCourtAssignmentAlgorithm(
            gameEvaluator: GameEvaluator(),
            seed: 42,
          ),
        ),
        players,
      ),
    );
    addTearDown(notifier.dispose);
    MatchSettingsSelection? selection;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              selection = await showDialog<MatchSettingsSelection>(
                context: context,
                builder: (_) => MatchSettingsDialog(
                  notifier: notifier,
                  isRecalc: false,
                ),
              );
            },
            child: const Text('種目設定'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('種目設定'));
    await tester.pumpAndSettle();

    final alternative = find.textContaining('1面の代替案を適用');
    await tester.ensureVisible(alternative);
    await tester.tap(alternative);
    await tester.pumpAndSettle();
    await tester.tap(find.text('スタート'));
    await tester.pumpAndSettle();

    expect(selection?.settings.matchTypes, [MatchType.fixedDoubles]);
    await tester.runAsync(() => notifier.generateSessionWithSettings(
          selection!.settings,
          recommendation: selection!.recommendation,
        ));
    expect(history.sessions.single.games.single.type, MatchType.fixedDoubles);
  });
}
