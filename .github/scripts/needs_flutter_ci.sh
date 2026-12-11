#!/usr/bin/env bash
# PRで変わったファイルから、解析・テストとWeb版のビルドが必要かを決める。
#   run_flutter: 文書とリリースノートだけの変更では省く
# PR以外（手動実行など）では実行する。
set -euo pipefail

run_flutter=true

if [[ "$GITHUB_EVENT_NAME" == pull_request ]]; then
  changed_files=$(mktemp)
  trap 'rm -f "$changed_files"' EXIT

  # The PR checkout is a test merge. Its first parent is the base commit.
  if git diff --no-renames --name-only -z HEAD^1 HEAD > "$changed_files" &&
    [[ -s "$changed_files" ]]; then
    run_flutter=false
    while IFS= read -r -d '' path; do
      case "$path" in
        README.md | docs/*.md | .agents/skills/*.md | release/*.md) ;;
        *) run_flutter=true ;;
      esac
    done < "$changed_files"
  fi
fi

echo "run_flutter=$run_flutter" >> "$GITHUB_OUTPUT"
if [[ "$run_flutter" == false ]]; then
  echo "Documentation-only changes. Skipping Flutter setup and checks."
fi
