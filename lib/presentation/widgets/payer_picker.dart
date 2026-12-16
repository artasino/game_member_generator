import 'package:material_ui/material_ui.dart';

import '../../domain/entities/gender.dart';
import '../../domain/entities/player.dart';
import '../theme/app_colors.dart';
import 'common_widgets.dart';

/// 支払った人の欄。押すと [showPayerPicker] で選ぶ。
///
/// 選んだ人の名前を男女の色で出し、選んでいなければ「未設定」と出す。
class PayerField extends StatelessWidget {
  final String label;
  final List<Player> players;
  final String? payerId;
  final ValueChanged<String?> onChanged;

  const PayerField({
    super.key,
    this.label = '支払った人',
    required this.players,
    required this.payerId,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final payer = players.where((p) => p.id == payerId).firstOrNull;
    return InkWell(
      onTap: () async {
        final picked = await showPayerPicker(
          context,
          players: players,
          selectedId: payerId,
          title: label,
        );
        if (picked != null) onChanged(picked.id);
      },
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: const Icon(Icons.chevron_right),
        ),
        child: Text(
          payer?.name ?? '未設定',
          style: TextStyle(
            fontSize: 16,
            fontWeight: payer == null ? FontWeight.w400 : FontWeight.w700,
            color: payer == null
                ? AppColors.muted
                : GenderTheme.getColor(payer.gender),
          ),
        ),
      ),
    );
  }
}

/// 支払った人を選ぶ。名前・よみがなで探せ、男女に分けて並べる。
///
/// 閉じただけなら null、「未設定」を選んだら id が null の結果を返す。
Future<({String? id})?> showPayerPicker(
  BuildContext context, {
  required List<Player> players,
  required String? selectedId,
  String title = '支払った人',
}) {
  return showModalBottomSheet<({String? id})>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (context) => _PayerPicker(
      players: players,
      selectedId: selectedId,
      title: title,
    ),
  );
}

class _PayerPicker extends StatefulWidget {
  final List<Player> players;
  final String? selectedId;
  final String title;

  const _PayerPicker({
    required this.players,
    required this.selectedId,
    required this.title,
  });

  @override
  State<_PayerPicker> createState() => _PayerPickerState();
}

class _PayerPickerState extends State<_PayerPicker> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final query = _search.text.trim().toLowerCase();
    final matches = widget.players
        .where((p) =>
            query.isEmpty ||
            p.name.toLowerCase().contains(query) ||
            p.yomigana.toLowerCase().contains(query))
        .toList()
      ..sort((a, b) {
        final key = (a.yomigana.isEmpty ? a.name : a.yomigana)
            .compareTo(b.yomigana.isEmpty ? b.name : b.yomigana);
        return key;
      });
    final groups = {
      for (final gender in Gender.values)
        gender: matches.where((p) => p.gender == gender).toList(),
    };

    Widget row(String text, String? id, {Color? color}) {
      final selected = widget.selectedId == id;
      return ListTile(
        title: Text(
          text,
          style: TextStyle(
            fontSize: 17,
            fontWeight: id == null ? FontWeight.w400 : FontWeight.w700,
            color: color,
          ),
        ),
        trailing: selected
            ? Icon(Icons.check, color: theme.colorScheme.primary)
            : null,
        selected: selected,
        onTap: () => Navigator.pop(context, (id: id)),
      );
    }

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      builder: (context, controller) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(
              widget.title,
              style: theme.textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              controller: _search,
              decoration: const InputDecoration(
                hintText: '名前・よみがなで検索',
                prefixIcon: Icon(Icons.search),
                isDense: true,
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
          Expanded(
            child: ListView(
              controller: controller,
              children: [
                if (query.isEmpty) row('未設定', null, color: AppColors.muted),
                for (final MapEntry(key: gender, value: players)
                    in groups.entries)
                  if (players.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                      child: Text(
                        gender == Gender.male ? '男性' : '女性',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: GenderTheme.getColor(gender),
                        ),
                      ),
                    ),
                    for (final p in players)
                      row(p.name, p.id, color: GenderTheme.getColor(p.gender)),
                  ],
                if (matches.isEmpty && query.isNotEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      '見つかりません',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.muted),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
