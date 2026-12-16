import 'package:material_ui/material_ui.dart';
import '../theme/app_colors.dart';

class ManualScreen extends StatelessWidget {
  const ManualScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('使い方ガイド')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          _GuideSection(
            first: true,
            title: '当日の早見表',
            items: [
              '開始前：「メンバー」で今日の参加者をオンにし、「試合」から最初の試合を作ります。',
              '試合間：参加・休憩の変更を反映し、「試合」の「次の試合」から次の試合を作ります。「スタート」の後、コートと休憩欄を確認します。',
              '終了後：「費用計算」の「出費を追加」で明細を入力し、「精算」で集金額を確認します。',
            ],
          ),
          _SituationSection(
            children: [
              _Situation(
                  title: '遅刻した人が到着した',
                  body:
                      '参加中のメンバーを長押しして「遅刻」を選び、何試合目から参加するか入力します。同じメニューから変更や解除もできます。開始前は出場にも休憩にも入らず、開始の試合では種目と同時出場制限を守れる範囲で優先されます。次の試合からは参加後の出場機会を基準にします。到着がずれたら次の試合を作る前に番号を修正し、次回の練習前に遅刻設定を見直してください。'),
              _Situation(
                  title: '次の試合だけ休む',
                  body:
                      '「メンバー」で対象者の「一時休み」をオンにします。休んだ試合が終わったら、次の試合を作る前にオフにします。一時休み中も、自動種目選択で使う平均出場回数には含まれます。'),
              _Situation(
                  title: '途中で帰る人がいる',
                  body:
                      '「メンバー」で対象者の「早退」をオンにします。以降の試合の出場候補と、自動種目選択で使う平均出場回数の集計対象から外れます。それまでの出場記録は残ります。'),
              _Situation(
                title: '育児で2人が同時に出られない',
                body:
                    '「メンバー情報を編集」の「同時出場制限」で相手を指定します。試合の設定で休む人の名前をタップし、「休む側を選ぶ」で指定して「適用」を押します。もう一方は出場候補に残ります。2人で1枠までを目安に出場回数を調整し、人数によっては2人とも休む場合があります。',
              ),
              _Situation(
                title: '試合発表後にけが人が出た',
                body:
                    '「試合」の右上の「⋯ → 選手を入れ替える」か、選手名の長押しから、休憩欄の交代相手を選びます。入れ替えは表示中の試合に反映されます。次の試合以降も休む場合は「一時休み」または「早退」を設定します。',
              ),
            ],
          ),
          _GuideSection(
            title: '参加メンバーを準備する',
            items: [
              '「メンバー」の右上の＋から登録します。カードをタップして当日の参加を切り替え、長押しでメニューを開きます。「今日の参加から外す」は直後に取り消せます。登録を消すときは「メンバー情報を編集 → メンバー登録を削除」で氏名を確認します。CSV・JSONの読み込みと書き出しは右上のメニューにあります。',
              '子守りなどで同時に出場できない2人は、メンバーの長押しメニューかメンバー編集の「同時出場制限」で相手を選びます。自動生成では2人を同じラウンドに出場させません。',
              '次のラウンドだけ休む人は、メンバーのメニューから「一時休み」を選びます。以降のラウンドすべてを休む場合は「早退」を選びます。',
            ],
          ),
          _GuideSection(
            title: '固定ペアを設定する',
            items: [
              'メンバーを長押しするか「メンバー情報を編集」を開き、「混合の固定ペア」または「同性の固定ペア」で相手を選びます。設定は相手側にも反映されます。',
              '混合の固定ペアは、2人とも出場する試合で片方が混合に入ると、混合の枠が足りる範囲で同じチームにします。片方が通常の休憩に入る場合は、連続休みや出場回数の公平さを保てるときに出場者を入れ替えることがあります。育児担当、一時休み、早退、遅刻で出場開始前の人は呼びません。',
              '同性の固定ペアは、2人とも男子ダブルスまたは女子ダブルスに出る場合に同じチームにします。発表後は運営者の判断で手動交代できます。',
            ],
          ),
          _GuideSection(
            title: '試合を作成する',
            items: [
              '参加メンバーが4人以上になったら、「試合」で「最初の試合を作成」を押します。次のラウンドは右下の「次の試合」、表示中のラウンドを作り直すときは「作り直す」を使います。',
              '設定画面の「自動」ではコート数から形式が提案され、「手動」ではコートごとに形式を選べます。「スタート」で作成し、コート別の組み合わせと休憩メンバーを確認します。',
              'ペアを替えても同じ4人が繰り返し集まらないように調整します。混合と同性ダブルスの両方があるときは、出場した回の混合の枠数に応じて機会を分けます。男子ダブルスだけの回など、種目の都合で出られなかった人にはその回の出場機会を加算しません。',
              '同じ出場メンバーが続くときに確認が表示されることがあります。連続休みを避けるルールを続けるか、表示された人数と休みの長さを確認して今回だけ入れ替えるかを選べます。',
              '離れて見せるときは、右上の全画面アイコンでコートだけを大きく映せます。もう一度アイコンを押すと戻ります。',
            ],
          ),
          _GuideSection(
            title: '選手を手動で交代する',
            items: [
              '表示中のラウンドで、交代する選手を長押しします。右上の「⋯ → 選手を入れ替える」から最初の選手を選ぶこともできます。次に交代相手をタップします。',
              '例として、けがをした選手と休憩欄の選手を交代できます。手動交代では、試合形式や同時出場制限を外れる交代も運営者の判断で行えます。',
              '交代相手を選ぶ前なら「終了」で入れ替え操作を閉じます。交代後に直前の操作を取り消すには、画面上部の「元に戻す」アイコンから「戻す」を押します。',
            ],
          ),
          _GuideSection(
            title: '試合を生成できないとき',
            items: [
              '人数不足が表示されたら、当日の参加設定と一時休み・早退を確認します。人数に合わせてコートを減らすか、試合形式を見直します。',
              '同時出場制限で組めない場合は、ペアの片方が休めるようにコート数や形式を見直します。',
            ],
          ),
          _GuideSection(
            title: '練習会の費用を精算する',
            items: [
              '「費用計算」の「出費を追加」から、コート代やシャトル・ボール代などを入力します。消耗品は在庫から選ぶか、単価と使用数を入力できます。',
              '明細をタップして立替者を設定します。費用ごとに分担対象を指定するときは「男女」を選び、明細で対象を指定します。',
              '画面上部にひとりの集金額が大きく、その下に合計と余り・不足が表示されます。「精算」では集金額を変えられ、立て替えた人に渡す額も確認できます。シャトルの使用数を入力した日は、日付を確認し「シャトル○個の使用を記録」で消費記録を残せます。記録はメニューの「シャトル消費履歴」で見られます。',
            ],
          ),
          _GuideSection(
            title: 'データをバックアップする',
            items: [
              '「その他」の「バックアップを書き出す」で、メンバー・試合履歴・費用・シャトル在庫などを1つのファイルに保存します。機種変更やサイトデータの削除の前に書き出してください。',
              '「バックアップから復元」で保存したファイルを選ぶと、今のデータがすべてバックアップの内容に置き換わります。',
            ],
          ),
        ],
      ),
    );
  }
}

/// 見出し。上に線を引いて区切り、箱やアイコンは付けない。
class _Heading extends StatelessWidget {
  final String title;
  final bool first;

  const _Heading(this.title, {this.first = false});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: first ? 12 : 28, bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!first) ...[
            const Divider(height: 0),
            const SizedBox(height: 20),
          ],
          Semantics(
            header: true,
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: AppColors.text,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SituationSection extends StatelessWidget {
  final List<_Situation> children;

  const _SituationSection({required this.children});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Heading('こんなときは'),
        ...children,
      ],
    );
  }
}

class _Situation extends StatelessWidget {
  final String title;
  final String body;

  const _Situation({required this.title, required this.body});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w700, height: 1.6),
          ),
          const SizedBox(height: 2),
          Text(body, style: const TextStyle(height: 1.7)),
        ],
      ),
    );
  }
}

class _GuideSection extends StatelessWidget {
  final String title;
  final List<String> items;
  final bool first;

  const _GuideSection({
    required this.title,
    required this.items,
    this.first = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Heading(title, first: first),
        for (final item in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(item, style: const TextStyle(height: 1.7)),
          ),
      ],
    );
  }
}
