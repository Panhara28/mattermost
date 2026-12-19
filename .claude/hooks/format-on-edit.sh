#!/usr/bin/env bash
# PostToolUse hook for Edit/Write: auto-formats the edited file by language.
# Never blocks. If a formatter isn't installed, it is skipped silently.
# Requires: jq or node
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

FILE="$(json_field 'tool_input.file_path' 2>/dev/null)" || exit 0
FILE="${FILE//\\//}"
{ [ -z "$FILE" ] || [ ! -f "$FILE" ]; } && exit 0

has() { command -v "$1" >/dev/null 2>&1; }
ROOT="${CLAUDE_PROJECT_DIR:-.}"
ROOT="${ROOT//\\//}"

# Nearest webapp directory with its own eslint (the core webapp or a plugin's webapp).
webapp_eslint() {
  local dir
  dir="$(dirname -- "$1")"
  while [ "$dir" != "/" ] && [ "$dir" != "." ] && [ -n "$dir" ]; do
    if [ -x "$dir/node_modules/.bin/eslint" ]; then echo "$dir/node_modules/.bin/eslint"; return 0; fi
    [ "$dir" = "$ROOT" ] && break
    dir="$(dirname -- "$dir")"
  done
  return 1
}

case "$FILE" in
  */server/enterprise/*) exit 0 ;; # never touch enterprise-licensed code
  *.go)
    if has goimports; then goimports -w "$FILE" >/dev/null 2>&1 || true
    elif has gofmt; then gofmt -w "$FILE" >/dev/null 2>&1 || true
    fi
    ;;
  *.ts|*.tsx|*.js|*.jsx|*.mjs|*.cjs)
    # The Mattermost webapp formats through eslint (stylistic rules), not prettier.
    if ESLINT="$(webapp_eslint "$FILE")"; then
      (cd "$(dirname -- "$(dirname -- "$(dirname -- "$ESLINT")")")" && "$ESLINT" --fix --quiet "$FILE" >/dev/null 2>&1) || true
    fi
    ;;
  *.sh)
    if has shellcheck; then
      # Report shellcheck warnings back to Claude without blocking.
      OUT="$(shellcheck -f gcc "$FILE" 2>&1)" || { echo "shellcheck findings in $FILE:" >&2; echo "$OUT" | head -20 >&2; }
    fi
    ;;
  *.yml|*.yaml)
    case "$FILE" in
      */.github/workflows/*) if has actionlint; then
          OUT="$(actionlint "$FILE" 2>&1)" || { echo "actionlint findings in $FILE:" >&2; echo "$OUT" | head -20 >&2; }
        fi ;;
    esac
    ;;
esac

exit 0
