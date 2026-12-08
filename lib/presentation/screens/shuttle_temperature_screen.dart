import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

class ShuttleTemperatureScreen extends StatelessWidget {
  const ShuttleTemperatureScreen({super.key});

  static final _source = Uri.parse('https://www.yonex.co.jp/lp/f-80/');

  Future<void> _openSource(BuildContext context) async {
    var opened = false;
    try {
      opened = await launchUrl(_source, mode: LaunchMode.externalApplication);
    } catch (error) {
      debugPrint('Failed to open shuttle guide source: $error');
    }
    if (opened || !context.mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('出典ページを開けませんでした。')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ranges = [
      '33°C以上',
      '27–33°C',
      '22–28°C',
      '17–23°C',
      '12–18°C',
      '7–13°C',
      '7°C以下',
    ];

    return Scaffold(
      appBar: AppBar(title: Text('温度とシャトル早見表')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [
                Text('ヨネックス水鳥シャトル', style: theme.textTheme.titleMedium),
                const SizedBox(height: 12),
                Card(
                  margin: EdgeInsets.zero,
                  clipBehavior: Clip.antiAlias,
                  child: Table(
                    columnWidths: const {1: FlexColumnWidth(1.4)},
                    defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                    border: TableBorder(
                      horizontalInside: BorderSide(
                        color: theme.colorScheme.outlineVariant,
                      ),
                    ),
                    children: [
                      TableRow(
                        decoration: BoxDecoration(
                          color: theme.colorScheme.secondaryContainer,
                        ),
                        children: [
                          _cell('温度表示番号', theme.textTheme.titleSmall),
                          _cell('適正温度', theme.textTheme.titleSmall),
                        ],
                      ),
                      for (final (index, range) in ranges.indexed)
                        TableRow(
                          children: [
                            _cell('${index + 1}', theme.textTheme.titleLarge),
                            _cell(range, theme.textTheme.titleMedium),
                          ],
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                    '体育館内の気温を目安に選びます。適正範囲は重なるため、たとえば22℃では3番と4番の両方が該当します。取り扱う番号は製品によって異なります。',
                    style: theme.textTheme.bodyMedium),
                const SizedBox(height: 8),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    onPressed: () => _openSource(context),
                    icon: const Icon(Icons.open_in_new, size: 18),
                    label: Text('出典：ヨネックス公式「ニューオフィシャル」'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _cell(String text, TextStyle? style) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
        child: Text(text, textAlign: TextAlign.center, style: style),
      );
}
