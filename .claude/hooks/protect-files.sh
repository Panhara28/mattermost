#!/usr/bin/env bash
# PreToolUse hook for Read/Grep/Glob/Edit/Write: blocks access to enterprise-licensed code (any tool),
# and blocks writing to secret files, licensing files and the agent's own guardrails.
# Exit 2 = block (stderr is shown to Claude).
# Requires: jq or node
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

INPUT="$(cat)"
TOOL="$(printf '%s' "$INPUT" | json_field 'tool_name')" || {
  echo "protect-files: could not parse hook input; blocking to be safe." >&2
  exit 2
}
FILE="$(printf '%s' "$INPUT" | json_field 'tool_input.file_path|tool_input.notebook_path|tool_input.path')"
PATTERN="$(printf '%s' "$INPUT" | json_field 'tool_input.pattern|tool_input.glob')"

# Normalize: forward slashes, lower-case drive letters don't matter for the checks below.
FILE="${FILE//\\//}"
PROJ="${CLAUDE_PROJECT_DIR:-}"
PROJ="${PROJ//\\//}"
REL="${FILE#"$PROJ"/}"
BASE="$(basename -- "${FILE:-.}")"

block() {
  echo "BLOCKED by protect-files: ${REL:-$PATTERN} ($1)." >&2
  exit 2
}

# --- Clean room: no tool may read, search or write enterprise-licensed code (CLAUDE.md rule 9) ---
for target in "$FILE" "$PATTERN"; do
  [ -z "$target" ] && continue
  case "$target" in
    *server/enterprise|*server/enterprise/*|*LICENSE.enterprise*|*source-available-license*|*/enterprise/abac*) \
      block "enterprise-licensed code: clean-room rule. Report the path to the human instead" ;;
  esac
  # The sibling enterprise repo (../enterprise), however the path is written.
  case "$target" in
    */Research/enterprise|*/Research/enterprise/*|../enterprise|../enterprise/*|../../enterprise|../../enterprise/*) \
      block "enterprise repo: clean-room rule" ;;
  esac
done

# Everything below only concerns writes.
case "$TOOL" in
  Edit|Write|MultiEdit|NotebookEdit) ;;
  *) exit 0 ;;
esac
[ -z "$FILE" ] && exit 0

# Secrets (allow the .env.example template).
case "$BASE" in
  .env.example|.env.sample|.env.template|sample.env) ;;
  .env|.env.*) block "secret env file. Ask the human to change this file" ;;
  *.pem|*.key|*.p12|*.pfx|id_rsa*|id_ed25519*) block "private key / certificate. Ask the human to change this file" ;;
esac
case "$REL" in
  secrets/*|*/secrets/*) block "secrets directory. Ask the human to change this file" ;;
esac

# Licensing files and license-check code (CLAUDE.md rules 10-11).
case "$REL" in
  LICENSE.txt|NOTICE.txt|server/public/LICENSE.txt|*/LICENSE|*/LICENSE.txt|LICENSE) \
    block "licensing file. Ask the human to change this file" ;;
  server/channels/utils/license*.go|server/channels/utils/license-public-key*|server/public/model/license.go|\
  server/channels/app/platform/license.go|server/einterfaces/license.go) \
    block "license-check code is hands-off (no license bypass)" ;;
esac

# The agent must not weaken its own guardrails.
case "$REL" in
  .claude/settings.json|.claude/settings.local.json|.claude/hooks/*) block "agent guardrail config. Ask the human to change this file" ;;
  .github/CODEOWNERS|.github/scripts/license-guard.sh|.github/workflows/security.yml|.github/workflows/fork-guard.yml) \
    block "security gate or code ownership rules. Ask the human to change this file" ;;
esac

# Lock files are only changed by package managers, never hand-edited.
case "$BASE" in
  package-lock.json|pnpm-lock.yaml|yarn.lock|go.sum) block "lock file - use the package manager instead" ;;
esac

exit 0
