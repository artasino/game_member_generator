part of 'match_history_widgets.dart';

class RestingContainer extends StatelessWidget {
  final Session session;
  final PlayerStatsPool pool;
  final double scale;
  final double maxWidth;
  final String? selectedPlayerId;
  final Function(Player) onPlayerTap;
  final Function(Player) onPlayerLongPress;

  const RestingContainer({
    super.key,
    required this.session,
    required this.pool,
    required this.scale,
    required this.maxWidth,
    this.selectedPlayerId,
    required this.onPlayerTap,
    required this.onPlayerLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sortedResting = List<Player>.from(session.restingPlayers)
      ..sort((a, b) => a.gender == b.gender
          ? a.name.compareTo(b.name)
          : (a.gender == Gender.male ? -1 : 1));

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          border: Border(
              top: BorderSide(
                  color: theme.colorScheme.outlineVariant, width: 1.5))),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Row(
          children: [
            Text(
              '休憩 (${session.restingPlayers.length}名)',
              style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: theme.colorScheme.secondary),
            ),
            const SizedBox(width: 12),
            ...sortedResting.map((p) => Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: RestingChip(
                    player: p,
                    isSelected: selectedPlayerId == p.id,
                    consecutiveRests: pool.all
                        .firstWhere((ps) => ps.player.id == p.id)
                        .stats
                        .consecutiveRests,
                    isRestingByConstraint: p.excludedPartnerId != null &&
                        session.games.any((g) =>
                            g.teamA.containsPlayer(p.excludedPartnerId!) ||
                            g.teamB.containsPlayer(p.excludedPartnerId!)),
                    onTap: () => onPlayerTap(p),
                    onLongPress: () => onPlayerLongPress(p),
                    scale: scale,
                  ),
                )),
          ],
        ),
      ),
    );
  }
}

class RestingChip extends StatelessWidget {
  final Player player;
  final bool isSelected;
  final int consecutiveRests;
  final bool isRestingByConstraint;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final double scale;

  const RestingChip({
    super.key,
    required this.player,
    required this.isSelected,
    required this.consecutiveRests,
    this.isRestingByConstraint = false,
    required this.onTap,
    required this.onLongPress,
    required this.scale,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = GenderTheme.getColor(player.gender);
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected
              ? theme.colorScheme.primaryContainer
              : color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
              color: isSelected
                  ? theme.colorScheme.primary
                  : color.withValues(alpha: 0.3)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (player.isEarlyDeparture) ...[
              Tooltip(
                message: '早退',
                child: Icon(Icons.exit_to_app,
                    size: 14, color: theme.colorScheme.error),
              ),
              const SizedBox(width: 4),
            ] else ...[
              if (player.isMustRest) ...[
                const Icon(Icons.coffee_outlined, size: 14, color: Colors.brown),
                const SizedBox(width: 4),
              ],
              if (isRestingByConstraint) ...[
                const Icon(Icons.child_care, size: 14, color: Colors.orange),
                const SizedBox(width: 4),
              ],
              if (consecutiveRests >= 2) ...[
                Icon(Icons.bedtime, size: 14, color: color),
                const SizedBox(width: 4),
                Text(
                  '$consecutiveRests',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: color,
                      ),
                ),
                const SizedBox(width: 4),
              ],
            ],
            Text(
              player.name,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
                color: isSelected
                    ? theme.colorScheme.onPrimaryContainer
                    : Colors.black87,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
