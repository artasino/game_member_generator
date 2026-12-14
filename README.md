# Game Member Generator

バドミントン・テニス・卓球などの練習会で、コートごとの組み合わせと休憩メンバーを決めるFlutterアプリです。参加者の登録から試合進行、当日の費用計算まで扱えます。

- [ブラウザで使う](https://game-member-generator.web.app/)
- 組み合わせ生成の紹介ページ [使い方](https://game-member-generator.web.app/guide/) · [バドミントンのダブルス組み合わせアプリ](https://game-member-generator.web.app/badminton/) · [テニス](https://game-member-generator.web.app/tennis/)
- [練習会の運営マニュアルを読む](docs/manual.md)

iPhoneでは、初回に通信できる場所で準備すると圏外でも使えます。 [iPhoneでのオフライン準備](docs/manual.md#iphoneでオフラインに備える)

## 最初のラウンドを作る

1. **メンバー**で参加者を登録し、当日参加する人をオンにします。
2. **試合**タブで**最初の試合を作成**を押します。自動で試合形式を提案する場合はコート数を選び、自分で決める場合はコートごとの試合形式を選びます。
3. **スタート**を押し、コート別の組み合わせと休憩メンバーを確認します。次のラウンドは右下の **＋** から作成します。

アプリ内では **その他 → マニュアル** からも手順を確認できます。

## できること

- **組み合わせの自動生成**。出場・休憩の履歴、ペアや対戦相手の重複を考慮し、組み合わせを作ります。男子・女子・混合ダブルスに加え、性別の組み合わせを指定しない形式も選べます。
- **同時出場制限と手動交代**。子守りなどで同時に出場できないペアを設定すると、自動生成に反映されます。けがなどの際は、運営者の判断で試合形式や同時出場制限を外れる交代もできます。
- **メンバー管理**。当日の参加、一時休み、早退を設定できます。メンバー一覧はCSV・JSONで読み込み・書き出しできます。
- **費用計算**。コート代やシャトル・ボール代をまとめ、全員または男女別の集金額と立替額を確認できます。

## 試合生成を変更する方へ

- [試合生成の要件と判断順](docs/matchmaking.md) で、生成の流れ、手動操作の例外、要件に対応する実装とテストを確認できます。
- [品質評価と再現手順](docs/match-quality.md) では、練習会を通した休み、種目、組み合わせの偏りを変更前後で比較できます。

## 開発・公開

Flutter環境で次のコマンドを実行すると、Chromeでアプリを起動できます。

```sh
flutter pub get
flutter run -d chrome
```

`master` 宛てのPRでは、GitHub Actionsで整形・静的解析・Flutterテストを実行します。あわせて、公開と同じ手順でオフライン用のWeb版を組み立てられるかを確かめます。文書とリリースノートだけの変更では、どちらも省きます。

配布版を公開するには、[`release/next.md`](release/next.md) の `# vX.Y.Z` の行を次の番号に変え、その下の「変更概要」を書き換えて `master` にマージします。[リリース用ワークフロー](.github/workflows/release.yml) がその番号でタグとリリースを作り、[公開用ワークフロー](.github/workflows/deploy_firebase_hosting.yml) を呼びます。公開用ワークフローはWeb版をビルドして、Firebase Hostingに公開します。Windows版の配布はv3.22.0で終えました。パソコンでは、EdgeやChromeでWeb版をアプリとしてインストールして使います。同じ番号のリリースがすでにあるときは何もせず、最新より小さい番号のときは止まります。公開が途中で失敗したときは、Actions の **Release** を手で実行すると、`release/next.md` の番号のリリースを公開し直します。

GitHubの **Releases** でバージョンタグ（例 `v2.4.0`）を指定して **Publish release** を押しても、同じように公開できます。

Web版のバージョンは公開タグから取得します。Web版のビルド時に、対象バージョンまでの公開済みGitHubリリースノートから変更概要を取り込みます。リリースノートは「変更概要」見出しの下に、利用者向けの変更を日本語の箇条書きで記載します。Web版では **その他 → バージョン** で確認できます。

Firebase Hostingへの公開には、プロジェクト `game-member-generator` にデプロイできるサービスアカウントのJSONを、GitHub Actionsのシークレット `FIREBASE_SERVICE_ACCOUNT_GAME_MEMBER_GENERATOR` に設定します。

## 検索向け紹介ページの公開確認

紹介ページは `web/guide/`、`web/badminton/`、`web/tennis/` にあります。Firebase HostingではFlutterのビルド成果物 `build/web` と一緒に配信されます。公開後、各ページと `/robots.txt`、`/sitemap.xml` がHTTP 200を返し、各ページをJavaScriptなしで読めることと「アプリを開く」から既存のルートURLへ移動できることを確認します。

1. [Google Search Console](https://search.google.com/search-console/) で、URLプレフィックス `https://game-member-generator.web.app/` のプロパティを追加します。
2. 所有権が未確認の場合は、Search Consoleの指示に従います。HTMLタグ方式では、発行されたメタタグを `web/index.html` の `<head>` に追加し、既存のリリース手順で公開してから「確認」を押します。
3. 「サイトマップ」で `sitemap.xml` を送信します。「URL検査」で紹介ページの正規URLを検査し、必要に応じてインデックス登録をリクエストします。
4. データが蓄積されたら、「検索パフォーマンス」でページと検索語句を絞り込み、表示回数、クリック数、平均掲載順位を確認します。

Search Consoleでの所有権確認、サイトマップ送信、URL検査は本番公開後に、プロパティの権限を持つアカウントで行います。
