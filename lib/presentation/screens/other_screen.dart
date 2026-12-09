import 'dart:convert';
import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config/app_config.dart';
import '../../domain/entities/release_note.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import 'backup_section.dart';
import 'manual_screen.dart';
import 'shuttle_temperature_screen.dart';
import 'web_app_install_screen.dart';

enum InquiryCategory { bug, request, other }

class OtherScreen extends StatefulWidget {
  const OtherScreen({super.key});

  @override
  State<OtherScreen> createState() => _OtherScreenState();
}

class _OtherScreenState extends State<OtherScreen> {
  String _versionText = '';
  String _appVersion = '';
  List<ReleaseNote> _loadedReleaseNotes = [];
  bool _isInitialized = false;

  ReleaseNote? get _currentReleaseNote => _loadedReleaseNotes
      .where((note) => note.version == _appVersion)
      .firstOrNull;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_isInitialized) return;
    _isInitialized = true;
    _versionText = '取得できませんでした';
    _loadInitialData();
  }

  Future<void> _loadInitialData() async {
    // Load the bundled history first so native fallback is deterministic.
    await _loadNotes();
    if (mounted) await _loadVersion();
  }

  Future<void> _loadNotes() async {
    try {
      final String response =
          await rootBundle.loadString('assets/changelog.json');
      final List<dynamic> data = json.decode(response);
      final notes = data
          .map((json) => ReleaseNote.fromJson(json as Map<String, dynamic>))
          .toList();

      if (!mounted) return;
      setState(() {
        _loadedReleaseNotes = notes;
      });
    } catch (e) {
      debugPrint('Failed to load changelog: $e');
    }
  }

  Future<void> _loadVersion() async {
    const webVersion = String.fromEnvironment('APP_VERSION');
    const webBuild = String.fromEnvironment('APP_BUILD_NUMBER');
    var version = webVersion;
    var build = webBuild;
    if (!kIsWeb || version.isEmpty) {
      try {
        final packageInfo = await PackageInfo.fromPlatform();
        version = packageInfo.version.trim();
        build = packageInfo.buildNumber.trim();
      } catch (e) {
        debugPrint('Failed to load app version: $e');
      }
    }

    if (!mounted) return;
    setState(() {
      if (version.isNotEmpty && (kIsWeb || version != '0.0.0')) {
        _appVersion = version;
        _versionText = build.isEmpty ? 'v$version' : 'v$version+$build';
      } else if (!kIsWeb && _loadedReleaseNotes.isNotEmpty) {
        _appVersion = _loadedReleaseNotes.first.version;
        _versionText = 'v$_appVersion';
      }
    });
  }

  String _inquiryLabel(InquiryCategory category) {
    return switch (category) {
      InquiryCategory.bug => '不具合',
      InquiryCategory.request => '機能改善要望',
      InquiryCategory.other => 'その他',
    };
  }

  Future<void> _showReleaseHistory() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'アップデート履歴',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: _loadedReleaseNotes.length,
                    separatorBuilder: (_, __) => const Divider(height: 20),
                    itemBuilder: (context, index) {
                      final note = _loadedReleaseNotes[index];
                      return _ReleaseNoteContent(note: note);
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _showVersionChanges() async {
    final currentNote = _currentReleaseNote;
    if (currentNote == null) {
      if (_loadedReleaseNotes.isNotEmpty) await _showReleaseHistory();
      return;
    }

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'このバージョンの変更内容',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: SingleChildScrollView(
                    child: _ReleaseNoteContent(note: currentNote),
                  ),
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: () {
                      Navigator.of(context).pop();
                      _showReleaseHistory();
                    },
                    icon: const Icon(Icons.history),
                    label: Text('すべての履歴を見る'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _showInquiryOptions() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'ご意見・お問い合わせ',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              _buildSemanticTile(
                leading: const Icon(Icons.bug_report_outlined),
                title: '不具合を報告する',
                semanticLabel: '不具合を報告する',
                semanticHint: 'タップして外部フォームを開きます。',
                onTap: () => _launchInquiry(InquiryCategory.bug),
              ),
              _buildSemanticTile(
                leading: const Icon(Icons.lightbulb_outline),
                title: '機能改善を要望する',
                semanticLabel: '機能改善を要望する',
                semanticHint: 'タップして外部フォームを開きます。',
                onTap: () => _launchInquiry(InquiryCategory.request),
              ),
              _buildSemanticTile(
                leading: const Icon(Icons.chat_outlined),
                title: 'その他のお問い合わせ',
                semanticLabel: 'その他のお問い合わせ',
                semanticHint: 'タップして外部フォームを開きます。',
                onTap: () => _launchInquiry(InquiryCategory.other),
              ),
              const SizedBox(height: 16),
            ],
          ),
        );
      },
    );
  }

  Future<void> _launchInquiry(InquiryCategory category) async {
    Navigator.pop(context);
    final packageInfo = await PackageInfo.fromPlatform();
    String osVersion = 'Unknown';
    if (kIsWeb) {
      osVersion = 'Web';
    } else if (Platform.isAndroid) {
      final androidInfo = await DeviceInfoPlugin().androidInfo;
      osVersion = 'Android ${androidInfo.version.release}';
    } else if (Platform.isIOS) {
      final iosInfo = await DeviceInfoPlugin().iosInfo;
      osVersion = 'iOS ${iosInfo.systemVersion}';
    }

    const String formBaseUrl =
        'https://docs.google.com/forms/d/e/1FAIpQLScSUXfMzuuritwD9rcNPlak6ELnwiVTFPnn2RaRBkNzkP02vQ/viewform';

    final Uri url = Uri.parse(formBaseUrl).replace(queryParameters: {
      'usp': 'pp_url',
      'entry.371796673': _inquiryLabel(category),
      'entry.1693838828':
          '【環境情報】\nApp: v${packageInfo.version}\nOS: $osVersion\n\n【お問い合わせ内容】\n',
    });

    if (await canLaunchUrl(url)) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('フォームを開けませんでした')),
        );
      }
    }
  }

  Future<void> _showPrivacyPolicy() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'プライバシーポリシー',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 16),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '1. 情報の収集',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        Text(
                            '本アプリでは、お問い合わせ時にメールアドレス、端末情報（OSバージョン、機種名）、およびお問い合わせ内容を収集します。'),
                        const SizedBox(height: 12),
                        Text(
                          '2. 利用目的',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        Text('収集した情報は、不具合の調査、機能改善の検討、およびお問い合わせへの回答のみに利用します。'),
                        const SizedBox(height: 12),
                        Text(
                          '3. 第三者提供',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        Text('法令に基づく場合を除き、取得した個人情報を第三者に提供することはありません。'),
                        const SizedBox(height: 12),
                        Text(
                          '4. データの管理',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        Text('収集したデータは、Google Cloud Firestore にて適切に管理・保存されます。'),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildSemanticTile({
    required Widget leading,
    required String title,
    String? subtitle,
    required String semanticLabel,
    required String semanticHint,
    VoidCallback? onTap,
  }) {
    return Semantics(
      button: onTap != null,
      label: semanticLabel,
      hint: semanticHint,
      child: ListTile(
        leading: leading,
        title: Text(title),
        subtitle: subtitle == null ? null : Text(subtitle),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }

  Future<void> _openSupportPage() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('外部サイトへ移動'),
        content: Text('応援ページ（外部サイト）へ移動します。よろしいですか？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text('キャンセル'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text('移動する'),
          ),
        ],
      ),
    );

    if (ok == true) {
      final url = Uri.parse('https://ofuse.me/37202113/letter');
      if (await canLaunchUrl(url)) {
        await launchUrl(url, mode: LaunchMode.externalApplication);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('その他'),
        centerTitle: true,
      ),
      body: ListView(
        padding:
            const EdgeInsets.fromLTRB(AppSpacing.lg, 12, AppSpacing.lg, 20),
        children: [
          _SectionCard(
            title: 'サポート',
            children: [
              _buildSemanticTile(
                leading: const Icon(Icons.feedback_outlined),
                title: 'ご意見・お問い合わせ',
                subtitle: '不具合の報告や機能改善の要望はこちら',
                semanticLabel: 'ご意見・お問い合わせ。1タップでカテゴリ選択へ進みます。',
                semanticHint: 'タップしてお問い合わせカテゴリを選択します。',
                onTap: _showInquiryOptions,
              ),
              const Divider(height: 0),
              _buildSemanticTile(
                leading: const Icon(Icons.menu_book_outlined),
                title: 'マニュアル',
                subtitle: '基本操作と進行手順を確認できます。',
                semanticLabel: 'マニュアル。アプリの使い方ガイドを開きます。',
                semanticHint: 'タップして画面を開きます。',
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const ManualScreen(),
                    ),
                  );
                },
              ),
              const Divider(height: 0),
              _buildSemanticTile(
                leading: const Icon(Icons.add_to_home_screen_outlined),
                title: 'iPhoneにWebアプリを追加',
                subtitle: 'Safari・Chromeからホーム画面に追加する手順',
                semanticLabel: 'iPhoneにWebアプリを追加',
                semanticHint: 'タップして画面を開きます。',
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const WebAppInstallScreen(),
                    ),
                  );
                },
              ),
              const Divider(height: 0),
              _buildSemanticTile(
                leading: const Icon(Icons.thermostat_outlined),
                title: '温度とシャトル早見表',
                subtitle: '使用時の気温からシャトルの番号を確認',
                semanticLabel: '温度とシャトル早見表',
                semanticHint: 'タップして画面を開きます。',
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const ShuttleTemperatureScreen(),
                    ),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 12),
          const _SectionCard(
            title: 'データのバックアップ',
            children: [BackupTiles()],
          ),
          const SizedBox(height: 12),
          _SectionCard(
            title: '応援',
            children: [
              _buildSemanticTile(
                leading: const Icon(Icons.volunteer_activism_outlined),
                title: '🏸 応援する',
                subtitle: '開発者が無償で作成しています。\n練習のお供に役立ったら、ぜひ応援をお願いします！',
                semanticLabel: '応援ページ。外部サイトで開発者を支援します。',
                semanticHint: 'タップすると外部サイトへ移動確認ダイアログを表示します。',
                onTap: _openSupportPage,
              ),
            ],
          ),
          const SizedBox(height: 12),
          _SectionCard(
            title: 'アプリ情報',
            children: [
              _buildSemanticTile(
                leading: const Icon(Icons.tag_outlined),
                title: 'バージョン',
                subtitle: '$_versionText (Build: ${AppConfig.buildDate})',
                semanticLabel: 'バージョン情報 $_versionText と変更内容を表示します。',
                semanticHint: 'タップして更新内容の詳細モーダルを開きます。',
                onTap: _showVersionChanges,
              ),
              const Divider(height: 0),
              _buildSemanticTile(
                leading: const Icon(Icons.description_outlined),
                title: 'プライバシーポリシー',
                subtitle: '個人情報の取り扱い方針を確認できます。',
                semanticLabel: 'プライバシーポリシー。情報の収集と利用方針を表示します。',
                semanticHint: 'タップしてモーダルを開きます。',
                onTap: _showPrivacyPolicy,
              ),
              const Divider(height: 0),
              _buildSemanticTile(
                leading: const Icon(Icons.info_outline),
                title: 'ライセンス情報',
                subtitle: '利用ライブラリのライセンス一覧を確認できます。',
                semanticLabel: 'ライセンス情報。OSSライセンス一覧を開きます。',
                semanticHint: 'タップして画面を開きます。',
                onTap: () {
                  showLicensePage(
                    context: context,
                    applicationName: 'Game Member Generator',
                    applicationVersion: _versionText,
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.children,
  });

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Card(
      margin: EdgeInsets.zero,
      color: AppColors.card,
      elevation: 0,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(AppRadius.lg)),
        side: BorderSide(color: AppColors.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Semantics(
              header: true,
              child: Text(
                title,
                style: textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
          ),
          ...children,
        ],
      ),
    );
  }
}

class _ReleaseNoteContent extends StatelessWidget {
  const _ReleaseNoteContent({required this.note});

  final ReleaseNote note;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'v${note.version}',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              note.date,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.outline,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ...note.changes.map(
          (change) => Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text('• $change'),
          ),
        ),
      ],
    );
  }
}
