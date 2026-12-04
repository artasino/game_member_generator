---
name: gmg-release
description: Publish a GitHub release for artasino/game_member_generator. Use when asked to create a release, bump the minor version, or publish a maintenance release, including 「マイナーリリースして」 and 「メンテナンスリリース作って」.
---

# Game Member Generator のリリース

リリースの公開を依頼されたときに使う。現在の [README](../../../README.md) と [配布ワークフロー](../../../.github/workflows/deploy_firebase_hosting.yml) を確認する。

## 公開対象を確認する

1. `gh release list` で最新の公開済み安定版を確認し、`git fetch origin master --tags` で `master` とタグを更新する。
2. 前回のタグが `origin/master` の祖先にあることを確認し、`git log --oneline PREVIOUS_TAG..origin/master` と差分で公開対象を把握する。ユーザーが入れたい変更を挙げている場合は、そのPRのマージ状態と対象コミットへの取り込みを確認する。
3. バージョンの明示指定があればそれに従う。マイナーは `v2.21.1 → v2.22.0`、メンテナンスは `v2.21.1 → v2.21.2` のように進める。新しいタグや同名リリースがすでに存在する場合は内容を確認する。既存タグの移動や既存リリースの上書きは別の操作として扱う。
4. 公開するコミットのSHAを `git rev-parse origin/master` で確定する。必要な変更がマージされていない場合は、そのことを伝えてから公開範囲を確認する。

## リリースノートを書く

一時ファイルに `## 変更概要` の見出しと、日本語の短い箇条書きを書く。画面や操作がどう変わるかを利用者の言葉で伝える。PR番号、リファクタリング、テスト、CI、ドキュメントのみの変更は省く。アプリ内マニュアルの追加など、利用者が画面で確認できる変更は含める。Web版はビルド時にこの概要を取り込む。

## 公開と確認

公開対象のSHA、タグ、一時ファイルのパスを設定して実行する。

```sh
gh release create "$release_tag" --target "$release_commit" \
  --title "Release $release_tag" --notes-file "$release_notes" --latest
gh release view "$release_tag" --json url,isDraft,publishedAt,assets
gh run list --workflow deploy_firebase_hosting.yml --event release \
  --branch "$release_tag" --limit 1 --json url,status,conclusion
```

リリース公開がWeb版のFirebaseデプロイとWindows ZIPの添付を起動する。公開直後に実行が一覧へ出なければ再確認する。公開URL、主な変更、配布の確認時点の状態を伝える。デプロイ完了まで依頼されている場合は、同じ実行を追跡し、Webの公開とWindows ZIPの添付を確認する。
