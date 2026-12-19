#!/usr/bin/env bash
# License guard: fails if a change brings enterprise-licensed code into our work, imports enterprise packages,
# touches license-check code, or re-enables the "sourceavailable" build tag. See CLAUDE.md rules 9, 10 and 14.
#
# Usage: .github/scripts/license-guard.sh <base-ref> [<head-ref>] [<branch-name>]
#   base-ref     what the change is compared with, e.g. origin/main
#   head-ref     the change, default HEAD
#   branch-name  the PR's head branch, default the current branch. Branches named chore/upstream-sync-*
#                bring in upstream Mattermost's own files, so upstream-owned paths only warn there.
#
# It reads diffs and file headers by machine; nobody reads enterprise code. It never prints the content of a
# matching line, only file names and line numbers.
set -euo pipefail

BASE="${1:?usage: license-guard.sh <base-ref> [<head-ref>] [<branch-name>]}"
HEAD="${2:-HEAD}"
BRANCH="${3:-$(git rev-parse --abbrev-ref HEAD)}"
ROOT="$(git rev-parse --show-toplevel)"
cd "$ROOT"

SYNC=""
case "$BRANCH" in chore/upstream-sync-*) SYNC=1 ;; esac

errors=0
warnings=0
fail() { echo "::error::license-guard: $*"; errors=$((errors + 1)); }
warn() { echo "::warning::license-guard: $*"; warnings=$((warnings + 1)); }
upstream_only() { if [ -n "$SYNC" ]; then warn "$* (upstream sync: a human must review it)"; else fail "$*"; fi; }

# Paths that hold enterprise-licensed code. Our changes never touch them.
ENTERPRISE_RE='^(server/enterprise/|LICENSE\.enterprise$|docs/develop/integrate/plugins/source-available-license/)'
# License-check code: hands-off (no license bypass).
LICENSE_CODE_RE='^(server/channels/utils/license[^/]*\.go|server/channels/utils/license-public-key[^/]*|server/public/model/license\.go|server/channels/app/platform/license\.go|server/einterfaces/license\.go)$'
# Header text of the enterprise / source-available licenses.
HEADER_RE='(Source[- ]Available License|Enterprise Edition (License|Subscription)|See LICENSE\.enterprise|licensed under the Mattermost (Enterprise|Source Available))'
# Files where these words may appear as documentation of the rules themselves.
SELF_RE='^(\.github/scripts/license-guard(\.test)?\.sh|\.claude/|CLAUDE\.md$|AGENTS\.md$|docs/(plans/|core-changes|upstream-sync|dev-setup|baseline-tests|branding)|CHANGES\.md$|\.ignore$)'
CODE_RE='\.(go|ts|tsx|js|jsx|mjs|cjs|scss|css|sql|sh|py|rb|java|kt|swift|proto|tmpl|html)$|(^|/)(Makefile|Dockerfile[^/]*)$'

# 1. The sourceavailable build tag stays off (CC-001).
makefile="$(git show "$HEAD:server/Makefile")"
if ! grep -q 'OURFORK_NO_SOURCEAVAILABLE' <<< "$makefile"; then
  fail "server/Makefile lost the OURFORK_NO_SOURCEAVAILABLE marker (CC-001)."
fi
if grep -Eq '^[^#]*sourceavailable' <<< "$makefile"; then
  fail "server/Makefile enables the sourceavailable build tag. Remove it again (CC-001)."
fi

# 2. Changed paths.
changed="$(git diff --name-only --diff-filter=ACMR "$BASE...$HEAD")"
while IFS= read -r path; do
  [ -z "$path" ] && continue
  if [[ "$path" =~ $ENTERPRISE_RE ]]; then
    upstream_only "$path is enterprise-licensed; our changes must not touch it."
  elif [[ "$path" =~ $LICENSE_CODE_RE ]]; then
    upstream_only "$path is license-check code; it is hands-off (CLAUDE.md rule 10)."
  fi
done <<< "$changed"

# 3. Added lines: enterprise license headers, enterprise imports, license bypass.
current=""
lineno=0
while IFS= read -r line; do
  case "$line" in
    "+++ b/"*) current="${line#+++ b/}"; continue ;;
    "+++ "*|"--- "*) continue ;;
    "@@ "*) lineno="$(sed -E 's/^@@ -[0-9,]+ \+([0-9]+).*/\1/' <<< "$line")"; continue ;;
  esac
  [ -z "$current" ] && continue
  if [[ "$line" == +* ]]; then
    text="${line:1}"
    if [[ ! "$current" =~ $ENTERPRISE_RE ]] && [[ ! "$current" =~ $SELF_RE ]] && [[ "$current" =~ $CODE_RE ]]; then
      if grep -Eiq "$HEADER_RE" <<< "$text"; then
        upstream_only "$current:$lineno adds enterprise/source-available license text."
      fi
      if [[ "$current" == *.go ]] && grep -Eq '"github\.com/mattermost/(mattermost/server/v8/enterprise|enterprise)(/|")' <<< "$text"; then
        upstream_only "$current:$lineno imports an enterprise package."
      fi
      if grep -Eq 'BuildEnterpriseReady[^=]*=[[:space:]]*"?true' <<< "$text"; then
        fail "$current:$lineno sets BuildEnterpriseReady to true (license bypass)."
      fi
      if [[ "$current" != server/Makefile ]] && grep -Eq 'sourceavailable' <<< "$text"; then
        fail "$current:$lineno mentions the sourceavailable build tag (CC-001)."
      fi
    fi
    lineno=$((lineno + 1))
  fi
done < <(git diff -U0 --no-color --diff-filter=ACMR "$BASE...$HEAD")

# 4. Our own code (plugins/, services/, deploy/) never carries enterprise headers, whatever the diff.
for dir in plugins services deploy; do
  while IFS= read -r hit; do
    [ -n "$hit" ] && fail "${hit#"$HEAD":} carries enterprise/source-available license text."
  done < <(git grep -lEi "$HEADER_RE" "$HEAD" -- "$dir" 2>/dev/null || true)
done

echo "license-guard: ${errors} error(s), ${warnings} warning(s). Base ${BASE}, head ${HEAD}, branch ${BRANCH}."
[ "$errors" -eq 0 ]
