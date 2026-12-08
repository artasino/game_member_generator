// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Japanese (`ja`).
class AppLocalizationsJa extends AppLocalizations {
  AppLocalizationsJa([String locale = 'ja']) : super(locale);

  @override
  String get appTitle => 'Game Member Generator';

  @override
  String get navMembers => 'メンバー';

  @override
  String get navMatchHistory => '試合履歴';

  @override
  String get navExpense => '費用計算';

  @override
  String get navOther => 'その他';

  @override
  String get shuttleGuideTitle => '温度とシャトル早見表';

  @override
  String get shuttleGuideSubtitle => '使用時の気温からシャトルの番号を確認';

  @override
  String get shuttleGuideScope => 'ヨネックス水鳥シャトル';

  @override
  String get shuttleGuideNumber => '温度表示番号';

  @override
  String get shuttleGuideTemperature => '適正温度';

  @override
  String shuttleGuideAtLeast(String temperature) {
    return '$temperature以上';
  }

  @override
  String shuttleGuideAtMost(String temperature) {
    return '$temperature以下';
  }

  @override
  String get shuttleGuideNote =>
      '体育館内の気温を目安に選びます。適正範囲は重なるため、たとえば22℃では3番と4番の両方が該当します。取り扱う番号は製品によって異なります。';

  @override
  String get shuttleGuideSource => '出典：ヨネックス公式「ニューオフィシャル」';

  @override
  String get shuttleGuideSourceFailed => '出典ページを開けませんでした。';

  @override
  String get manualGuideTitle => '使い方ガイド';

  @override
  String get manualQuickTitle => '当日の早見表';

  @override
  String get manualQuickBefore => '開始前：「メンバー」で今日の参加者をオンにし、「試合履歴」から最初の試合を作ります。';

  @override
  String get manualQuickBetween =>
      '試合間：参加・休憩の変更を反映し、「試合履歴」の＋から次の試合を作ります。「スタート」の後、コートと休憩欄を確認します。';

  @override
  String get manualQuickAfter => '終了後：「費用計算」の「出費を追加」で明細を入力し、「支払調整」で集金額を確認します。';

  @override
  String get manualSituationsTitle => '状況別の操作例';

  @override
  String get manualLateTitle => '遅刻した人が到着した';

  @override
  String get manualLateBody =>
      '参加中のメンバーを長押しするか、⋯を押して「遅刻」を選び、何試合目から参加するか入力します。同じメニューから変更や解除もできます。開始前は出場にも休憩にも入らず、開始の試合では種目と同時出場制限を守れる範囲で優先されます。次の試合からは参加後の出場機会を基準にします。到着がずれたら次の試合を作る前に番号を修正し、次回の練習前に遅刻設定を見直してください。';

  @override
  String get manualBreakTitle => '次の試合だけ休む';

  @override
  String get manualBreakBody =>
      '「メンバー」で対象者の「一時休み」をオンにします。休んだ試合が終わったら、次の試合を作る前にオフにします。一時休み中も、自動種目選択で使う平均出場回数には含まれます。';

  @override
  String get manualLeaveTitle => '途中で帰る人がいる';

  @override
  String get manualLeaveBody =>
      '「メンバー」で対象者の「早退」をオンにします。以降の試合の出場候補と、自動種目選択で使う平均出場回数の集計対象から外れます。それまでの出場記録は残ります。';

  @override
  String get manualChildcareTitle => '育児で2人が同時に出られない';

  @override
  String get manualChildcareBody =>
      '「メンバー情報を編集」の「同時出場制限」で相手を指定します。試合の設定で休む人の名前をタップし、「休む側を選ぶ」で指定して「適用」を押します。もう一方は出場候補に残ります。';

  @override
  String get manualInjuryTitle => '試合発表後にけが人が出た';

  @override
  String get manualInjuryBody =>
      '「試合履歴」の右上の「⋯ → 選手を入れ替える」か、選手名の長押しから、休憩欄の交代相手を選びます。入れ替えは表示中の試合に反映されます。次の試合以降も休む場合は「一時休み」または「早退」を設定します。';

  @override
  String get manualPrepareTitle => '参加メンバーを準備する';

  @override
  String get manualPrepareItem1 =>
      '「メンバー」の右上の＋から登録します。カードをタップして当日の参加を切り替え、⋯または長押しでメニューを開きます。「今日の参加から外す」は直後に取り消せます。登録を消すときは「メンバー情報を編集 → メンバー登録を削除」で氏名を確認します。CSV・JSONの読み込みと書き出しは右上のメニューにあります。';

  @override
  String get manualPrepareItem2 =>
      '子守りなどで同時に出場できない2人は、メンバー編集の「同時出場制限」で相手を選びます。自動生成では2人を同じラウンドに出場させません。';

  @override
  String get manualPrepareItem3 =>
      '次のラウンドだけ休む人は、メンバーのメニューから「一時休み」を選びます。以降のラウンドすべてを休む場合は「早退」を選びます。';

  @override
  String get manualGenerateTitle => '試合を作成する';

  @override
  String get manualGenerateItem1 =>
      '「試合履歴」で「最初の試合を作成」を押します。次のラウンドは右下の＋、表示中のラウンドを作り直すときは更新アイコンを使います。';

  @override
  String get manualGenerateItem2 =>
      '設定画面の「自動」ではコート数から形式が提案され、「手動」ではコートごとに形式を選べます。「スタート」で作成し、コート別の組み合わせと休憩メンバーを確認します。';

  @override
  String get manualGenerateItem3 =>
      '同じ出場メンバーが続くときに確認が表示されることがあります。連続休みを避けるルールを続けるか、表示された人数と休みの長さを確認して今回だけ入れ替えるかを選べます。';

  @override
  String get manualSwapTitle => '選手を手動で交代する';

  @override
  String get manualSwapItem1 =>
      '表示中のラウンドで、交代する選手を長押しします。右上の「⋯ → 選手を入れ替える」から最初の選手を選ぶこともできます。次に交代相手をタップします。';

  @override
  String get manualSwapItem2 =>
      '例として、けがをした選手と休憩欄の選手を交代できます。手動交代では、試合形式や同時出場制限を外れる交代も運営者の判断で行えます。';

  @override
  String get manualSwapItem3 =>
      '交代相手を選ぶ前なら「終了」で入れ替え操作を閉じます。交代後に直前の操作を取り消すには、画面上部の「元に戻す」アイコンから「戻す」を押します。';

  @override
  String get manualTroubleshootTitle => '試合を生成できないとき';

  @override
  String get manualTroubleshootItem1 =>
      '人数不足が表示されたら、当日の参加設定と一時休み・早退を確認します。人数に合わせてコートを減らすか、試合形式を見直します。';

  @override
  String get manualTroubleshootItem2 =>
      '同時出場制限で組めない場合は、ペアの片方が休めるようにコート数や形式を見直します。';

  @override
  String get manualExpenseTitle => '練習会の費用を精算する';

  @override
  String get manualExpenseItem1 =>
      '「費用計算」の「出費を追加」から、コート代やシャトル・ボール代などを入力します。消耗品は在庫から選ぶか、単価と使用数を入力できます。';

  @override
  String get manualExpenseItem2 =>
      '明細をタップして立替者を設定します。費用ごとに分担対象を指定するときは「男女」を選び、明細で対象を指定します。';

  @override
  String get manualExpenseItem3 =>
      '「支払調整」で1人あたりの集金額、収支、立替額を確認します。シャトルなどの使用数を入力した日は、日付を確認し「支払確定・記録を保存」で消費記録を残せます。';

  @override
  String get otherInquiryBug => '不具合';

  @override
  String get otherInquiryRequest => '機能改善要望';

  @override
  String get otherInquiryOther => 'その他';

  @override
  String get otherVersionFallback => '取得できませんでした';

  @override
  String get otherUpdateHistory => 'アップデート履歴';

  @override
  String get otherInquiryTitle => 'ご意見・お問い合わせ';

  @override
  String get otherInquiryReportBug => '不具合を報告する';

  @override
  String get otherInquiryRequestFeature => '機能改善を要望する';

  @override
  String get otherInquiryElse => 'その他のお問い合わせ';

  @override
  String get otherUnknown => 'Unknown';

  @override
  String get otherWeb => 'Web';

  @override
  String otherAndroid(String release) {
    return 'Android $release';
  }

  @override
  String otherIos(String version) {
    return 'iOS $version';
  }

  @override
  String otherInquiryTemplate(String appVersion, String osVersion) {
    return '【環境情報】\nApp: v$appVersion\nOS: $osVersion\n\n【お問い合わせ内容】\n';
  }

  @override
  String get otherOpenFormFailed => 'フォームを開けませんでした';

  @override
  String get otherPrivacyPolicy => 'プライバシーポリシー';

  @override
  String get otherPrivacySection1Title => '1. 情報の収集';

  @override
  String get otherPrivacySection1Body =>
      '本アプリでは、お問い合わせ時にメールアドレス、端末情報（OSバージョン、機種名）、およびお問い合わせ内容を収集します。';

  @override
  String get otherPrivacySection2Title => '2. 利用目的';

  @override
  String get otherPrivacySection2Body =>
      '収集した情報は、不具合の調査、機能改善の検討、およびお問い合わせへの回答のみに利用します。';

  @override
  String get otherPrivacySection3Title => '3. 第三者提供';

  @override
  String get otherPrivacySection3Body =>
      '法令に基づく場合を除き、取得した個人情報を第三者に提供することはありません。';

  @override
  String get otherPrivacySection4Title => '4. データの管理';

  @override
  String get otherPrivacySection4Body =>
      '収集したデータは、Google Cloud Firestore にて適切に管理・保存されます。';

  @override
  String get otherScreenTitle => 'その他';

  @override
  String get otherManual => 'マニュアル';

  @override
  String get otherInquiry => 'ご意見・お問い合わせ';

  @override
  String get otherInquirySubtitle => '不具合の報告や機能改善の要望はこちら';

  @override
  String get webInstallTitle => 'iPhoneにWebアプリを追加';

  @override
  String get webInstallSubtitle => 'Safari・Chromeからホーム画面に追加する手順';

  @override
  String get webInstallOpen =>
      '通信できる場所で、SafariまたはChromeでGame Member GeneratorのWeb版を開きます。';

  @override
  String get webInstallShare =>
      'Safariは「共有」を開きます。共有ボタンが見当たらない場合は「…」から「共有」を選びます。Chromeはアドレスバーの横の「共有」をタップします。';

  @override
  String get webInstallAdd =>
      '共有メニューを下にスクロールして「ホーム画面に追加」を選びます。「ウェブアプリとして開く」が表示されたらオンにして、右上の「追加」をタップします。';

  @override
  String get webInstallOffline =>
      'ホーム画面の「Game Member」アイコンから起動します。圏外で使う前に、通信できる状態で一度開き、機内モードでも同じアイコンから起動できることを確認します。';

  @override
  String get otherVersion => 'バージョン';

  @override
  String otherVersionBuild(String version, String buildDate) {
    return '$version (Build: $buildDate)';
  }

  @override
  String get otherLicenseInfo => 'ライセンス情報';

  @override
  String get otherSupportTitle => '🏸 応援する';

  @override
  String get otherSupportSubtitle =>
      '開発者が無償で作成しています。\n練習のお供に役立ったら、ぜひ応援をお願いします！';

  @override
  String get otherMoveToExternal => '外部サイトへ移動';

  @override
  String get otherMoveToExternalDescription => '応援ページ（外部サイト）へ移動します。よろしいですか？';

  @override
  String get otherSupportSectionTitle => 'サポート';

  @override
  String get otherInquirySemantic => 'ご意見・お問い合わせ。1タップでカテゴリ選択へ進みます。';

  @override
  String get otherInquirySemanticHint => 'タップしてお問い合わせカテゴリを選択します。';

  @override
  String get otherInquiryBottomSheetHint => 'タップして外部フォームを開きます。';

  @override
  String get otherManualSubtitle => '基本操作と進行手順を確認できます。';

  @override
  String get otherManualSemantic => 'マニュアル。アプリの使い方ガイドを開きます。';

  @override
  String get otherOpenScreenSemanticHint => 'タップして画面を開きます。';

  @override
  String get otherAppInfoSectionTitle => 'アプリ情報';

  @override
  String get otherNoReleaseHistory => '更新履歴はまだありません。';

  @override
  String get otherVersionChanges => 'このバージョンの変更内容';

  @override
  String get otherViewAllUpdateHistory => 'すべての履歴を見る';

  @override
  String otherVersionSemantic(String version) {
    return 'バージョン情報 $version と変更内容を表示します。';
  }

  @override
  String get otherReleaseDetailsSemanticHint => 'タップして更新内容の詳細モーダルを開きます。';

  @override
  String get otherPrivacySubtitle => '個人情報の取り扱い方針を確認できます。';

  @override
  String get otherPrivacySemantic => 'プライバシーポリシー。情報の収集と利用方針を表示します。';

  @override
  String get otherOpenSheetSemanticHint => 'タップしてモーダルを開きます。';

  @override
  String get otherLicenseSubtitle => '利用ライブラリのライセンス一覧を確認できます。';

  @override
  String get otherLicenseSemantic => 'ライセンス情報。OSSライセンス一覧を開きます。';

  @override
  String get otherCommunitySectionTitle => '応援';

  @override
  String get otherCommunitySupportSemantic => '応援ページ。外部サイトで開発者を支援します。';

  @override
  String get otherExternalLinkSemanticHint => 'タップすると外部サイトへ移動確認ダイアログを表示します。';

  @override
  String get commonCancel => 'キャンセル';

  @override
  String get otherMove => '移動する';
}
