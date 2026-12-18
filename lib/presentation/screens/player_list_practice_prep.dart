part of 'player_list_screen.dart';

/// 練習の準備（参加・固定ペア・夫婦・新しく来る人）を、AI などが書いた文から
/// まとめて入れる。
/// AI に頼む文の最初の行。頼む文には書き方の例があり、準備の文としても
/// 読めてしまうので、これで見分ける。
const _practicePrepPromptHead = 'バドミントンの練習の準備を、次の書き方で書いてください。';

extension _PlayerPracticePrep on _PlayerListScreenState {
  /// 練習準備のリンクから開いたときに、準備の確認を出す。
  Future<void> _openPendingPracticePrep() async {
    final text = PracticePrepLink.takePending();
    if (text == null || text.trim().isEmpty) return;
    await _playerNotifier.ready;
    if (!mounted) return;
    final prep = PracticePrep.parse(text);
    if (prep == null) {
      await _showPracticePrepInput(context, initial: text);
    } else {
      await _confirmPracticePrep(context, prep);
    }
  }

  Future<void> _showPracticePrepInput(BuildContext context,
      {String? initial}) async {
    var text = initial;
    if (text == null) {
      final clipboard = await Clipboard.getData(Clipboard.kTextPlain)
          .catchError((Object _) => null);
      if (clipboard?.text case final pasted?
          when PracticePrep.parse(pasted) != null &&
              !pasted.contains(_practicePrepPromptHead)) {
        text = pasted;
      }
    }
    if (!context.mounted) return;
    final prep = await showDialog<PracticePrep>(
      context: context,
      builder: (context) => _PracticePrepInputDialog(
        initial: text ?? '',
        prompt: () => _practicePrepPrompt(),
      ),
    );
    if (prep == null || !context.mounted) return;
    await _confirmPracticePrep(context, prep);
  }

  Future<void> _confirmPracticePrep(
      BuildContext context, PracticePrep prep) async {
    final plan = prep.plan(_playerNotifier.players);
    final deactivateOthers = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _PracticePrepConfirmDialog(plan: plan),
    );
    if (deactivateOthers == null || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final PracticePrepPlan applied;
    try {
      applied = await _playerNotifier.applyPracticePrep(prep,
          deactivateOthers: deactivateOthers);
    } on DuplicatePlayerNameException {
      messenger.showSnackBar(
          const SnackBar(content: Text(DuplicatePlayerNameException.message)));
      return;
    }
    final parts = [
      if (applied.changesAttendance) '参加${applied.attendingIds.length}人',
      if (applied.added.isNotEmpty) '新しく登録${applied.added.length}人',
      if (applied.fixedPairs.isNotEmpty) '固定ペア${applied.fixedPairs.length}組',
      if (applied.couples.isNotEmpty) '夫婦${applied.couples.length}組',
    ];
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
          content: Text(
              parts.isEmpty ? '変えるものはありませんでした' : '準備しました：${parts.join('、')}')));
  }

  /// AI に練習準備を書いてもらうための文。メンバーの名前と書き方を入れる。
  String _practicePrepPrompt() {
    final members = [..._playerNotifier.players]
      ..sort((a, b) => a.yomigana.compareTo(b.yomigana));
    final buffer = StringBuffer()
      ..writeln(_practicePrepPromptHead)
      ..writeln('名前は、下の「メンバー一覧」の名前をそのまま使ってください。')
      ..writeln('メンバー一覧にいない人は「新しく登録」に書いてください。')
      ..writeln('書かない項目は、行ごと省いてください。')
      ..writeln()
      ..writeln('練習準備')
      ..writeln('参加: 名前、名前、名前')
      ..writeln('固定ペア: 名前 + 名前')
      ..writeln('夫婦: 名前 + 名前')
      ..writeln('新しく登録: 名前（よみがな・男性 または 女性）')
      ..writeln()
      ..writeln('・固定ペアと夫婦は、1組ごとに1行にしてください。')
      ..writeln('・夫婦は、子どもを見るなどで同じ試合に出られない2人です。')
      ..writeln('・新しく登録した人は、自動で参加になります。')
      ..writeln();
    // iPhone のホーム画面のアプリでは、リンクはブラウザで開いてしまい取り込めない
    // ので、リンクは頼まない。
    if (PracticePrepLink.canOpen) {
      buffer
        ..writeln('書いた文とは別に、スマホで開くと準備を取り込めるリンクも作ってください。')
        ..writeln('リンクは、次の URL の後ろに、書いた文を URL エンコードしたものを付けます。')
        ..writeln('${PracticePrepLink.appUrl}#prep=')
        ..writeln();
    }
    buffer.writeln('メンバー一覧（名前・よみがな・性別）:');
    for (final player in members) {
      final gender = player.gender == Gender.female ? '女性' : '男性';
      final aliases =
          player.aliases.isEmpty ? '' : '、別名: ${player.aliases.join('／')}';
      buffer.writeln('- ${player.name}（${player.yomigana}・$gender$aliases）');
    }
    return buffer.toString();
  }
}

class _PracticePrepInputDialog extends StatefulWidget {
  final String initial;
  final String Function() prompt;

  const _PracticePrepInputDialog({required this.initial, required this.prompt});

  @override
  State<_PracticePrepInputDialog> createState() =>
      _PracticePrepInputDialogState();
}

class _PracticePrepInputDialogState extends State<_PracticePrepInputDialog> {
  late final _controller = TextEditingController(text: widget.initial);
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _copyPrompt() async {
    await Clipboard.setData(ClipboardData(text: widget.prompt()));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('AIに頼む文をコピーしました。AIに貼り付けて、今日の出欠などを伝えてください')));
  }

  void _next() {
    if (_controller.text.contains(_practicePrepPromptHead)) {
      setState(() => _error = 'AIに頼む文がそのまま入っています。AIが書いた準備の文を貼り付けてください');
      return;
    }
    final prep = PracticePrep.parse(_controller.text);
    if (prep == null || prep.isEmpty) {
      setState(() => _error = '「参加:」「固定ペア:」などの項目が見つかりません');
      return;
    }
    Navigator.pop(context, prep);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title:
          const Text('練習準備を入れる', style: TextStyle(fontWeight: FontWeight.w900)),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('参加・固定ペア・夫婦・新しく来る人を、まとめて入れます。'
                  'AIが書いた準備の文を貼り付けてください'),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _controller,
                minLines: 6,
                maxLines: 12,
                decoration: InputDecoration(
                  hintText: '練習準備\n参加: 佐藤、鈴木、山田\n固定ペア: 佐藤 + 山田\n'
                      '夫婦: 鈴木 + 林\n新しく登録: 山田 花子（やまだ はなこ・女性）',
                  errorText: _error,
                ),
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
              ),
              const SizedBox(height: AppSpacing.sm),
              TextButton(
                onPressed: _copyPrompt,
                child: const Text('AIに頼む文をコピー'),
              ),
              Text(
                  'メンバーの名前と書き方が入った文です。AIに貼り付けて、'
                  '今日の出欠などを伝えると、準備の文を作ってくれます'
                  '${PracticePrepLink.canOpen ? '（開くと取り込めるリンクも）' : ''}',
                  style: theme.textTheme.bodySmall),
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
        AppActionButton(label: '次へ', onPressed: _next),
      ],
    );
  }
}

/// 準備で変わることを見せて、確かめてもらう。「書いていない人は不参加に
/// する」かどうかを返す。
class _PracticePrepConfirmDialog extends StatefulWidget {
  final PracticePrepPlan plan;

  const _PracticePrepConfirmDialog({required this.plan});

  @override
  State<_PracticePrepConfirmDialog> createState() =>
      _PracticePrepConfirmDialogState();
}

class _PracticePrepConfirmDialogState
    extends State<_PracticePrepConfirmDialog> {
  bool _deactivateOthers = true;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final plan = widget.plan;
    final heading = theme.textTheme.titleSmall?.copyWith(
        fontWeight: FontWeight.bold, color: theme.colorScheme.onSurface);
    Widget name(Player player) => Text(
          player.name,
          style: TextStyle(
            color: GenderTheme.getColor(player.gender),
            fontWeight: FontWeight.w700,
          ),
        );
    Widget pair(Player a, Player b, [String? note]) => Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
          child: Wrap(
            spacing: AppSpacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              name(a),
              const Text('＋'),
              name(b),
              if (note != null) Text(note, style: theme.textTheme.bodySmall),
            ],
          ),
        );
    final attending = [
      for (final player in plan.roster.values)
        if (plan.attendingIds.contains(player.id)) player,
    ]..sort((a, b) => a.yomigana.compareTo(b.yomigana));
    final section = <Widget>[];
    void add(String title, List<Widget> children) {
      if (children.isEmpty) return;
      section
        ..add(const SizedBox(height: AppSpacing.lg))
        ..add(Text(title, style: heading))
        ..add(const SizedBox(height: AppSpacing.xs))
        ..addAll(children);
    }

    if (plan.changesAttendance) {
      add('参加 ${attending.length}人', [
        Wrap(
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.xs,
          children: [for (final player in attending) name(player)],
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('書いていない人は不参加にする'),
          value: _deactivateOthers,
          onChanged: (value) => setState(() => _deactivateOthers = value),
        ),
      ]);
    }
    add('新しく登録', [
      for (final player in plan.added)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
          child: Wrap(
            spacing: AppSpacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              name(player),
              Text(player.yomigana, style: theme.textTheme.bodySmall),
            ],
          ),
        ),
    ]);
    add('固定ペア', [
      for (final (a, b) in plan.fixedPairs)
        pair(a, b, a.gender == b.gender ? '同性' : '混合'),
    ]);
    add('夫婦（同時に出ない）', [
      for (final (a, b) in plan.couples) pair(a, b),
    ]);
    add('見つからなかった名前', [
      Text('メンバーの名前と同じに書き直すと入ります', style: theme.textTheme.bodySmall),
      for (final unknown in plan.unknownNames)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
          child: Text(unknown,
              style: TextStyle(
                  color: theme.colorScheme.error, fontWeight: FontWeight.bold)),
        ),
    ]);
    add('入れなかったもの', [
      for (final problem in plan.problems)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
          child: Text(problem),
        ),
    ]);

    return AlertDialog(
      title: const Text('練習準備', style: TextStyle(fontWeight: FontWeight.w900)),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('この内容で準備します'),
              ...section,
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
          label: '準備する',
          onPressed: () => Navigator.pop(context, _deactivateOthers),
        ),
      ],
    );
  }
}
