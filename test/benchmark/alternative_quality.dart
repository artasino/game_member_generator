import 'package:game_member_generator/domain/entities/game.dart';

typedef _Pair = (String, String);

_Pair _pair(String first, String second) =>
    first.compareTo(second) <= 0 ? (first, second) : (second, first);

({Set<_Pair> sameCourt, Set<_Pair> teammates}) _pairs(List<Game> games) {
  final sameCourt = <_Pair>{};
  final teammates = <_Pair>{};
  for (final game in games) {
    final a = game.teamA;
    final b = game.teamB;
    teammates.add(_pair(a.player1.id, a.player2.id));
    teammates.add(_pair(b.player1.id, b.player2.id));
    final court = [a.player1.id, a.player2.id, b.player1.id, b.player2.id];
    for (var i = 0; i < court.length; i++) {
      for (final otherPlayer in court.skip(i + 1)) {
        sameCourt.add(_pair(court[i], otherPlayer));
      }
    }
  }
  return (sameCourt: sameCourt, teammates: teammates);
}

/// Compares each offered option with the normal option using the same history.
class AlternativeQuality {
  final _sameCourtHistory = <_Pair>{};
  final _teammateHistory = <_Pair>{};
  var _normalNewSameCourtPairs = 0;
  var _alternativeNewSameCourtPairs = 0;
  var _normalNewTeammatePairs = 0;
  var _alternativeNewTeammatePairs = 0;
  var _additionalConsecutiveRests = 0;

  void offer({
    required List<Game> normal,
    required List<Game> alternative,
    required int additionalConsecutiveRests,
  }) {
    final normalPairs = _pairs(normal);
    final alternativePairs = _pairs(alternative);
    _normalNewSameCourtPairs +=
        normalPairs.sameCourt.difference(_sameCourtHistory).length;
    _alternativeNewSameCourtPairs +=
        alternativePairs.sameCourt.difference(_sameCourtHistory).length;
    _normalNewTeammatePairs +=
        normalPairs.teammates.difference(_teammateHistory).length;
    _alternativeNewTeammatePairs +=
        alternativePairs.teammates.difference(_teammateHistory).length;
    _additionalConsecutiveRests += additionalConsecutiveRests;
  }

  void addPlayedRound(List<Game> games) {
    final pairs = _pairs(games);
    _sameCourtHistory.addAll(pairs.sameCourt);
    _teammateHistory.addAll(pairs.teammates);
  }

  Map<String, int> report() => {
        'offeredNormalNewSameCourtPairs': _normalNewSameCourtPairs,
        'offeredAlternativeNewSameCourtPairs': _alternativeNewSameCourtPairs,
        'offeredNewSameCourtPairsDelta':
            _alternativeNewSameCourtPairs - _normalNewSameCourtPairs,
        'offeredNormalNewTeammatePairs': _normalNewTeammatePairs,
        'offeredAlternativeNewTeammatePairs': _alternativeNewTeammatePairs,
        'offeredNewTeammatePairsDelta':
            _alternativeNewTeammatePairs - _normalNewTeammatePairs,
        'offeredAdditionalRestEvents': _additionalConsecutiveRests,
      };
}
