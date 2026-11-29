import '../../entities/player.dart';

abstract class PlayerRepository {
  Future<List<Player>> getAll();

  Future<List<Player>> getActive();

  Future<void> add(Player player);

  Future<void> addAll(List<Player> players);

  Future<void> update(Player player);

  Future<void> updateAll(List<Player> players);

  /// Removes the player and clears other players’ restrictions linked to them.
  Future<void> remove(String id);

  /// Removes the players and clears restrictions linked to any of their IDs.
  Future<void> removeAll(List<String> ids);
}
