import 'package:material_ui/material_ui.dart';

import '../../domain/entities/player.dart';
import '../../domain/services/attendance_image_matcher.dart';
import '../theme/app_theme.dart';
import 'common_widgets.dart';

/// 画像から読んだ参加表をどう反映するか。
class ImageAttendanceDecision {
  final Set<String> attendingIds;
  final bool deactivateOthers;

  /// メンバーID → そのメンバーに結びつけた参加表の名前。
  final Map<String, String> newAliases;

  /// 名前ではないと選んだ文字。次からは出さない。
  final Set<String> notNames;

  const ImageAttendanceDecision(
      this.attendingIds, this.deactivateOthers, this.newAliases,
      [this.notNames = const {}]);
}

/// 「名前ではない」を選んだことを表す。
const _notName = #notName;

/// 見つかった人と、見つからなかった名前を確かめて、参加を決める。
Future<ImageAttendanceDecision?> showImageAttendanceDialog(
  BuildContext context,
  AttendanceMatchResult result,
  List<Player> players,
) {
  return showDialog<ImageAttendanceDecision>(
    context: context,
    barrierDismissible: false,
    builder: (context) =>
        _ImageAttendanceDialog(result: result, players: players),
  );
}

class _ImageAttendanceDialog extends StatefulWidget {
  final AttendanceMatchResult result;
  final List<Player> players;

  const _ImageAttendanceDialog({required this.result, required this.players});

  @override
  State<_ImageAttendanceDialog> createState() => _ImageAttendanceDialogState();
}

class _ImageAttendanceDialogState extends State<_ImageAttendanceDialog> {
  late final Set<String> _checked = {
    for (final match in widget.result.matches) match.player.id,
  };

  /// 見つからなかった名前 → 結びつけたメンバー。
  final Map<String, Player> _assigned = {};

  /// 名前ではないと選んだ文字。
  final Set<String> _notNames = {};
  bool _deactivateOthers = true;

  int get _attendingCount => _checked.length + _assigned.length;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final result = widget.result;
    final listed = result.listedCount;
    final heading = theme.textTheme.titleSmall?.copyWith(
        fontWeight: FontWeight.bold, color: theme.colorScheme.onSurface);
    return AlertDialog(
      title: const Text('画像から参加を設定',
          style: TextStyle(fontWeight: FontWeight.w900)),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                listed == null
                    ? '$_attendingCount人を参加にします'
                    : '参加表 $listed人のうち $_attendingCount人を参加にします',
                style: theme.textTheme.bodyLarge
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
              if (result.matches.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.lg),
                Text('見つかった人', style: heading),
                for (final match in result.matches)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: _checked.contains(match.player.id),
                    onChanged: (value) => setState(() {
                      if (value == true) {
                        _checked.add(match.player.id);
                      } else {
                        _checked.remove(match.player.id);
                      }
                    }),
                    title: _PlayerName(match.player),
                    subtitle: match.matchedName == match.player.name
                        ? null
                        : Text('参加表: ${match.matchedName}'),
                  ),
              ],
              if (result.unmatchedNames.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.lg),
                Text('誰か選んでください', style: heading),
                Text(
                  '選んだ人は、次からこの名前で自動で見つかります。'
                  '読み間違いの文字は「名前ではない」を選ぶと、次から出ません',
                  style: theme.textTheme.bodySmall,
                ),
                for (final name in result.unmatchedNames)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(
                      name,
                      style: _notNames.contains(name)
                          ? TextStyle(
                              color: theme.colorScheme.onSurfaceVariant,
                              decoration: TextDecoration.lineThrough)
                          : const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    trailing: _notNames.contains(name)
                        ? const Text('名前ではない')
                        : _assigned[name] == null
                            ? const Text('選ぶ')
                            : _PlayerName(_assigned[name]!),
                    onTap: () => _choose(name),
                  ),
              ],
              const SizedBox(height: AppSpacing.sm),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('参加表にない人は不参加にする'),
                value: _deactivateOthers,
                onChanged: (value) => setState(() => _deactivateOthers = value),
              ),
            ],
          ),
        ),
      ),
      actions: [
        AppActionButton(
          label: 'キャンセル',
          isPrimary: false,
          onPressed: () => Navigator.pop(context),
        ),
        AppActionButton(
          label: '参加にする',
          onPressed: () => Navigator.pop(
            context,
            ImageAttendanceDecision(
              {..._checked, for (final p in _assigned.values) p.id},
              _deactivateOthers,
              {for (final e in _assigned.entries) e.value.id: e.key},
              _notNames,
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _choose(String name) async {
    final taken = {
      ..._checked,
      for (final entry in _assigned.entries)
        if (entry.key != name) entry.value.id,
    };
    final candidates = widget.players.where((p) => !taken.contains(p.id));
    final chosen = await showModalBottomSheet<Object>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _MemberPicker(
        name: name,
        players: candidates.toList()
          ..sort((a, b) => a.yomigana.compareTo(b.yomigana)),
        canClear: _assigned.containsKey(name) || _notNames.contains(name),
      ),
    );
    if (chosen == null) return;
    setState(() {
      _assigned.remove(name);
      _notNames.remove(name);
      if (chosen is Player) {
        _assigned[name] = chosen;
      } else if (chosen == _notName) {
        _notNames.add(name);
      }
    });
  }
}

class _PlayerName extends StatelessWidget {
  final Player player;

  const _PlayerName(this.player);

  @override
  Widget build(BuildContext context) => Text(
        player.name,
        style: TextStyle(
          color: GenderTheme.getColor(player.gender),
          fontWeight: FontWeight.w700,
        ),
      );
}

/// 参加表の名前に当たるメンバーを選ぶ。選ばないときは「メンバーにいない」。
class _MemberPicker extends StatefulWidget {
  final String name;
  final List<Player> players;
  final bool canClear;

  const _MemberPicker(
      {required this.name, required this.players, required this.canClear});

  @override
  State<_MemberPicker> createState() => _MemberPickerState();
}

class _MemberPickerState extends State<_MemberPicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final query = AttendanceImageMatcher.normalize(_query);
    final players = widget.players
        .where((p) =>
            query.isEmpty ||
            AttendanceImageMatcher.normalize(p.name).contains(query) ||
            AttendanceImageMatcher.normalize(p.yomigana).contains(query))
        .toList();
    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              children: [
                Text('「${widget.name}」は誰ですか？',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  decoration: const InputDecoration(
                    hintText: '名前で探す',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: (value) => setState(() => _query = value.trim()),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          ListTile(
            title: Text(widget.canClear ? '選ぶのをやめる' : 'メンバーにいない'),
            onTap: () => Navigator.pop(context, false),
          ),
          ListTile(
            title: const Text('名前ではない（読み間違い）'),
            subtitle: const Text('次からこの文字は出しません'),
            onTap: () => Navigator.pop(context, _notName),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView.builder(
              controller: scrollController,
              itemCount: players.length,
              itemBuilder: (context, index) {
                final player = players[index];
                return ListTile(
                  title: _PlayerName(player),
                  subtitle: player.yomigana.isEmpty
                      ? null
                      : Text(player.yomigana,
                          style: Theme.of(context).textTheme.bodySmall),
                  onTap: () => Navigator.pop(context, player),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
