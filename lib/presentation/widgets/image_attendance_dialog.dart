import 'package:material_ui/material_ui.dart';

import '../../domain/entities/gender.dart';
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

  /// 「登録しない」を選んだ文字（読み間違いも含む）。次からは出さない。
  final Set<String> notNames;

  /// 新しく登録するメンバー。attendingIds と newAliases にも入っている。
  final List<Player> newPlayers;

  const ImageAttendanceDecision(
      this.attendingIds, this.deactivateOthers, this.newAliases,
      {this.notNames = const {}, this.newPlayers = const []});
}

/// 「登録しない」を選んだことを表す。
const _notRegister = #notRegister;

/// 「メンバーにいないので登録」を選んだことを表す。
const _register = #register;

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

  /// 「登録しない」を選んだ文字。
  final Set<String> _notNames = {};

  /// 見つからなかった名前 → 新しく登録するメンバー。
  final Map<String, Player> _newPlayers = {};
  bool _deactivateOthers = true;

  int get _attendingCount =>
      _checked.length + _assigned.length + _newPlayers.length;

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
                  '「登録しない」を選んだ文字は、次から出ません',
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
                        ? const Text('登録しない')
                        : _newPlayers[name] != null
                            ? Row(mainAxisSize: MainAxisSize.min, children: [
                                const Text('新しく登録'),
                                const SizedBox(width: AppSpacing.sm),
                                _PlayerName(_newPlayers[name]!),
                              ])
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
              {
                ..._checked,
                for (final p in _assigned.values) p.id,
                for (final p in _newPlayers.values) p.id,
              },
              _deactivateOthers,
              {
                for (final e in _assigned.entries) e.value.id: e.key,
                for (final e in _newPlayers.entries) e.value.id: e.key,
              },
              notNames: _notNames,
              newPlayers: _newPlayers.values.toList(),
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
        canClear: _assigned.containsKey(name) ||
            _notNames.contains(name) ||
            _newPlayers.containsKey(name),
      ),
    );
    if (chosen == null || !mounted) return;
    Player? newPlayer;
    if (chosen == _register) {
      newPlayer = await showDialog<Player>(
        context: context,
        builder: (context) => _NewMemberDialog(
          name: name,
          existing: [
            ...widget.players,
            for (final e in _newPlayers.entries)
              if (e.key != name) e.value,
          ],
        ),
      );
      if (newPlayer == null) return;
    }
    setState(() {
      _assigned.remove(name);
      _notNames.remove(name);
      _newPlayers.remove(name);
      if (chosen is Player) {
        _assigned[name] = chosen;
      } else if (chosen == _notRegister) {
        _notNames.add(name);
      } else if (newPlayer != null) {
        _newPlayers[name] = newPlayer;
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

/// 参加表の名前に当たるメンバーを選ぶ。メンバーにいなければ、新しく登録するか、
/// 登録しない（読み間違いの文字も）かを選ぶ。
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
            title: const Text('メンバーにいないので登録'),
            subtitle: const Text('新しいメンバーとして登録して、参加にします'),
            onTap: () => Navigator.pop(context, _register),
          ),
          ListTile(
            title: const Text('登録しない'),
            subtitle: const Text('読み間違いの文字もこちら。次からこの文字は出しません'),
            onTap: () => Navigator.pop(context, _notRegister),
          ),
          if (widget.canClear)
            ListTile(
              title: const Text('選ぶのをやめる'),
              onTap: () => Navigator.pop(context, false),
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

/// 参加表の名前から、新しいメンバーを登録する。
class _NewMemberDialog extends StatefulWidget {
  final String name;
  final List<Player> existing;

  const _NewMemberDialog({required this.name, required this.existing});

  @override
  State<_NewMemberDialog> createState() => _NewMemberDialogState();
}

class _NewMemberDialogState extends State<_NewMemberDialog> {
  late final _name = TextEditingController(text: widget.name);

  /// ひらがな・カタカナだけの名前なら、よみがなも入れておく。
  late final _yomigana = TextEditingController(
      text: RegExp(r'^[ぁ-ゖァ-ヺー\s]+$').hasMatch(widget.name)
          ? AttendanceImageMatcher.normalize(widget.name)
          : '');
  Gender? _gender;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _yomigana.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    final yomigana = _yomigana.text.trim();
    final gender = _gender;
    if (name.isEmpty || yomigana.isEmpty || gender == null) {
      setState(() => _error = '名前・よみがな・性別を入れてください');
      return;
    }
    if (widget.existing
        .any((p) => p.name.trim() == name && p.gender == gender)) {
      setState(() => _error = '同じ名前のメンバーがもういます');
      return;
    }
    Navigator.pop(
      context,
      Player(
        id: '${DateTime.now().microsecondsSinceEpoch}',
        name: name,
        yomigana: yomigana,
        gender: gender,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title:
          const Text('メンバーを登録', style: TextStyle(fontWeight: FontWeight.w900)),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _name,
                decoration: const InputDecoration(labelText: '名前'),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: _yomigana,
                autofocus: _yomigana.text.isEmpty,
                decoration: const InputDecoration(labelText: 'よみがな'),
              ),
              const SizedBox(height: AppSpacing.lg),
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<Gender>(
                  emptySelectionAllowed: true,
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: Gender.male, label: Text('男性')),
                    ButtonSegment(value: Gender.female, label: Text('女性')),
                  ],
                  selected: {if (_gender != null) _gender!},
                  onSelectionChanged: (selection) => setState(() {
                    _gender = selection.firstOrNull;
                    _error = null;
                  }),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(_error!,
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(color: theme.colorScheme.error)),
              ],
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
        AppActionButton(label: '登録', onPressed: _save),
      ],
    );
  }
}
