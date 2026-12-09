#!/usr/bin/env bash
# PRで変わったファイルから、どのチェックが必要かを決める。
#   run_flutter: 解析・テスト（文書とリリースノートだけの変更では省く）
#   run_windows: Windows版のビルド（Windows固有の設定や依存パッケージが変わったときだけ）
# PR以外（手動実行など）では、どちらも実行する。
set -euo pipefail

run_flutter=true
run_windows=true

if [[ "$GITHUB_EVENT_NAME" == pull_request ]]; then
  changed_files=$(mktemp)
  trap 'rm -f "$changed_files"' EXIT

  # The PR checkout is a test merge. Its first parent is the base commit.
  if git diff --no-renames --name-only -z HEAD^1 HEAD > "$changed_files" &&
    [[ -s "$changed_files" ]]; then
    run_flutter=false
    run_windows=false
    while IFS= read -r -d '' path; do
      case "$path" in
        README.md | docs/*.md | .agents/skills/*.md | release/*.md) ;;
        *) run_flutter=true ;;
      esac
      case "$path" in
        windows/* | pubspec.yaml | pubspec.lock | .github/workflows/build_windows.yaml | .github/scripts/needs_flutter_ci.sh)
          run_windows=true ;;
      esac
    done < "$changed_files"
  fi
fi

echo "run_flutter=$run_flutter" >> "$GITHUB_OUTPUT"
echo "run_windows=$run_windows" >> "$GITHUB_OUTPUT"
if [[ "$run_flutter" == false ]]; then
  echo "Documentation-only changes. Skipping Flutter setup and checks."
fi
if [[ "$run_windows" == false ]]; then
  echo "No Windows-specific changes. Skipping the Windows build (it still runs for every release)."
fi
