import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';

class WebAppInstallScreen extends StatelessWidget {
  const WebAppInstallScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final steps = [
      l10n.webInstallOpen,
      l10n.webInstallShare,
      l10n.webInstallAdd,
      l10n.webInstallOffline,
    ];

    return Scaffold(
      appBar: AppBar(title: Text(l10n.webInstallTitle)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          Card(
            child: Column(
              children: [
                for (final (index, step) in steps.indexed)
                  ListTile(
                    leading: CircleAvatar(child: Text('${index + 1}')),
                    title: Text(step),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
