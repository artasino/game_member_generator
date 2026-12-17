import '../entities/game.dart';

typedef AttendanceScore = ({double score, bool hasPartners});

class SessionScore {
  final double score;
  final List<Game> games;

  SessionScore(this.score, this.games);
}

class GameScore {
  final double score;
  final Game game;

  GameScore(this.score, this.game);
}
