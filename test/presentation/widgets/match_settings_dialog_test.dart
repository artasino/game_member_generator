import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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

void main() {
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
}
