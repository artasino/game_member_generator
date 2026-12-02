import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../l10n/app_localizations.dart';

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
      SnackBar(
          content: Text(AppLocalizations.of(context).shuttleGuideSourceFailed)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final ranges = [
      l10n.shuttleGuideAtLeast('33°C'),
      '27–33°C',
      '22–28°C',
      '17–23°C',
      '12–18°C',
      '7–13°C',
      l10n.shuttleGuideAtMost('7°C'),
    ];

    return Scaffold(
      appBar: AppBar(title: Text(l10n.shuttleGuideTitle)),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [
                Text(l10n.shuttleGuideScope,
                    style: theme.textTheme.titleMedium),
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
                          _cell(l10n.shuttleGuideNumber,
                              theme.textTheme.titleSmall),
                          _cell(l10n.shuttleGuideTemperature,
                              theme.textTheme.titleSmall),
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
                Text(l10n.shuttleGuideNote, style: theme.textTheme.bodyMedium),
                const SizedBox(height: 8),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    onPressed: () => _openSource(context),
                    icon: const Icon(Icons.open_in_new, size: 18),
                    label: Text(l10n.shuttleGuideSource),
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
