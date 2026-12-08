// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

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
  String get shuttleGuideTitle => 'Shuttle temperature guide';

  @override
  String get shuttleGuideSubtitle =>
      'Look up shuttle numbers by playing temperature';

  @override
  String get shuttleGuideScope => 'Yonex feather shuttles';

  @override
  String get shuttleGuideNumber => 'Shuttle number';

  @override
  String get shuttleGuideTemperature => 'Temperature range';

  @override
  String shuttleGuideAtLeast(String temperature) {
    return '$temperature and above';
  }

  @override
  String shuttleGuideAtMost(String temperature) {
    return '$temperature and below';
  }

  @override
  String get shuttleGuideNote =>
      'Use the temperature inside the venue. Ranges overlap: at 22°C, both numbers 3 and 4 are suitable. Available numbers vary by model.';

  @override
  String get shuttleGuideSource =>
      'Source: Yonex official New Official product page';

  @override
  String get shuttleGuideSourceFailed => 'Could not open the source page.';

  @override
  String get manualGuideTitle => 'User guide';

  @override
  String get manualQuickTitle => 'Practice-day checklist';

  @override
  String get manualQuickBefore =>
      'Before play: Enable today’s participants in Members and create the first round in Match History.';

  @override
  String get manualQuickBetween =>
      'Between rounds: Update participation and breaks, then tap + in Match History. After tapping スタート, check the courts and the rest list.';

  @override
  String get manualQuickAfter =>
      'After play: Enter expenses with 出費を追加 and review the amounts to collect in 支払調整.';

  @override
  String get manualSituationsTitle => 'What to do in common situations';

  @override
  String get manualLateTitle => 'A player arrives late';

  @override
  String get manualLateBody =>
      'For a player marked as attending, long-press their card or tap ⋯, select Late arrival (遅刻), and enter the first match number. Use the same menu to edit or clear it. Before then, they are excluded from play and rest. On that match they get priority within the format and participation restrictions. Later matches compare appearances against opportunities since arrival. Update the number if arrival changes, and review the setting before the next practice.';

  @override
  String get manualBreakTitle => 'A player needs a one-round break';

  @override
  String get manualBreakBody =>
      'Turn on 一時休み in the player’s menu. After the round they sat out, turn it off before generating another round. Their match count still contributes to the average used to select formats automatically.';

  @override
  String get manualLeaveTitle => 'A player leaves early';

  @override
  String get manualLeaveBody =>
      'Turn on 早退 in the player’s menu. They are excluded from future rounds and from the average used to select formats automatically. Their previous matches stay in the history.';

  @override
  String get manualChildcareTitle => 'Two players take turns on childcare';

  @override
  String get manualChildcareBody =>
      'Pair the players using 同時出場制限 in the member editor. In round setup, tap the name of the player on childcare, choose who will sit out, then tap 適用. The other player remains eligible.';

  @override
  String get manualInjuryTitle =>
      'A player is injured after the round is announced';

  @override
  String get manualInjuryBody =>
      'Choose 選手を入れ替える from the top-right menu in Match History or press and hold the injured player’s name, then choose a replacement from the rest list. The swap applies to the displayed round. Use 一時休み or 早退 if the player also needs to sit out future rounds.';

  @override
  String get manualPrepareTitle => 'Set up participants';

  @override
  String get manualPrepareItem1 =>
      'Tap + in Members to register a player. Tap a player card to change participation for today, or open its menu by tapping ⋯ or long-pressing. You can undo removing a player from today. To delete a registration, open the member editor and confirm the name. The top-right menu offers CSV and JSON import and export.';

  @override
  String get manualPrepareItem2 =>
      'For childcare or similar needs, edit a player and select their partner under the simultaneous play restriction. Automatic generation keeps them from playing in the same round.';

  @override
  String get manualPrepareItem3 =>
      'In the player’s menu, choose 一時休み for a one-round break or 早退 to sit out all remaining rounds.';

  @override
  String get manualGenerateTitle => 'Generate a round';

  @override
  String get manualGenerateItem1 =>
      'In Match History, tap 最初の試合を作成 to create the first round. Use + for the next round or the refresh icon to regenerate the displayed round.';

  @override
  String get manualGenerateItem2 =>
      'Choose 自動 for suggested formats based on the court count, or 手動 to pick each court’s format. Tap スタート and check the court assignments and players on break.';

  @override
  String get manualGenerateItem3 =>
      'If the same players would play again, a prompt may appear. Keep the current rest rule or review how many players would sit out and for how long before allowing a one-round exception.';

  @override
  String get manualSwapTitle => 'Swap players manually';

  @override
  String get manualSwapItem1 =>
      'Long-press the first player in the displayed round or select them via 選手を入れ替える in the top-right menu. Then tap the other player.';

  @override
  String get manualSwapItem2 =>
      'For example, swap an injured player with someone on break. Organizers can make manual exceptions to match formats and simultaneous play restrictions.';

  @override
  String get manualSwapItem3 =>
      'Tap 終了 to exit swap mode before selecting the second player. To undo the most recent action after a swap, tap the undo icon at the top and confirm with 戻す.';

  @override
  String get manualTroubleshootTitle => 'When a round cannot be generated';

  @override
  String get manualTroubleshootItem1 =>
      'If the app reports a shortage, check today’s participants and who is on a break or has left. Reduce the number of courts or adjust the match formats.';

  @override
  String get manualTroubleshootItem2 =>
      'If a simultaneous play restriction prevents generation, adjust the court count or formats so one player in the pair can sit out.';

  @override
  String get manualExpenseTitle => 'Settle practice expenses';

  @override
  String get manualExpenseItem1 =>
      'In Expenses, use 出費を追加 to enter court fees and equipment costs. Select supplies from inventory or enter the unit price and quantity used.';

  @override
  String get manualExpenseItem2 =>
      'Tap an expense to set who paid it. To assign expenses to different groups, select 男女 and set the group on each expense.';

  @override
  String get manualExpenseItem3 =>
      'Use 支払調整 to review the amount per person, balance and advances. If you entered equipment usage, check the date and tap 支払確定・記録を保存 to save the usage record.';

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
  String get webInstallTitle => 'Add the web app to your iPhone';

  @override
  String get webInstallSubtitle =>
      'Add it to your Home Screen from Safari or Chrome';

  @override
  String get webInstallOpen =>
      'While online, open the Game Member Generator web app in Safari or Chrome.';

  @override
  String get webInstallShare =>
      'In Safari, open Share. If you do not see Share, tap … then Share. In Chrome, tap Share next to the address bar.';

  @override
  String get webInstallAdd =>
      'Scroll down and choose Add to Home Screen. If Open as Web App is shown, turn it on, then tap Add.';

  @override
  String get webInstallOffline =>
      'Open Game Member from your Home Screen while online. Before going offline, turn on Airplane Mode and check that it opens from the same icon.';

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
  String get otherSupportSectionTitle => 'Support';

  @override
  String get otherInquirySemantic =>
      'Inquiry and feedback. Opens category selection in one tap.';

  @override
  String get otherInquirySemanticHint => 'Tap to choose an inquiry category.';

  @override
  String get otherInquiryBottomSheetHint => 'Tap to open the external form.';

  @override
  String get otherManualSubtitle => 'Review basic operations and workflow.';

  @override
  String get otherManualSemantic => 'Manual. Opens the app usage guide.';

  @override
  String get otherOpenScreenSemanticHint => 'Tap to open the screen.';

  @override
  String get otherAppInfoSectionTitle => 'App info';

  @override
  String get otherNoReleaseHistory => 'No release history yet.';

  @override
  String get otherVersionChanges => 'Changes in this version';

  @override
  String get otherViewAllUpdateHistory => 'View full history';

  @override
  String otherVersionSemantic(String version) {
    return 'Version information $version and its changes.';
  }

  @override
  String get otherReleaseDetailsSemanticHint =>
      'Tap to open update details in a modal.';

  @override
  String get otherPrivacySubtitle => 'Review the privacy handling policy.';

  @override
  String get otherPrivacySemantic =>
      'Privacy policy. Shows data collection and usage policy.';

  @override
  String get otherOpenSheetSemanticHint => 'Tap to open a modal sheet.';

  @override
  String get otherLicenseSubtitle => 'View licenses for third-party libraries.';

  @override
  String get otherLicenseSemantic =>
      'License information. Opens OSS license list.';

  @override
  String get otherCommunitySectionTitle => 'Support development';

  @override
  String get otherCommunitySupportSemantic =>
      'Support page. Helps the developer on an external site.';

  @override
  String get otherExternalLinkSemanticHint =>
      'Tap to show a confirmation dialog before opening an external site.';

  @override
  String get commonCancel => 'キャンセル';

  @override
  String get otherMove => '移動する';
}
