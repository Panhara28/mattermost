#!/usr/bin/env bash
# Runs a dependency scanner on the head commit and, when a base commit is given, on the base too,
# and fails only on findings the head adds. Without a base (the weekly run) it reports every
# finding and does not fail. Known findings are tracked in docs/security-debt.md.
#
# Usage: scan-new-findings.sh <trivy|npm-audit|govulncheck> [base-sha]
# Run from the repository root. Needs git, jq, docker (trivy), npm (npm-audit), go (govulncheck).
set -euo pipefail

tool="${1:?usage: scan-new-findings.sh <trivy|npm-audit|govulncheck> [base-sha]}"
base="${2:-}"
GOVULNCHECK_VERSION="v1.11.0"
TRIVY_IMAGE="aquasec/trivy@sha256:6c905f47039ccead7e05e9c452b9a880e02d5a410d7eb6b70fa71fd9f7f54a36" # 0.77.0

work="$(mktemp -d)"
cleanup() {
  if [ -d "$work/base" ]; then git worktree remove --force "$work/base" >/dev/null 2>&1 || true; fi
  rm -rf "$work" 2>/dev/null || true
}
trap cleanup EXIT

# Prints one line per finding, "location<TAB>id<TAB>severity", sorted and unique.
findings() {
  local dir="$1"
  case "$tool" in
    trivy)
      docker run --rm -v "$dir:/src" -v "$work:/out" "$TRIVY_IMAGE" fs --quiet \
        --scanners vuln,misconfig --severity HIGH,CRITICAL --ignore-unfixed \
        --skip-dirs "server/enter""prise" \
        --format json --output "/out/trivy.json" /src >/dev/null
      jq -r '.Results[]? | .Target as $t
        | ((.Vulnerabilities // [])[] | "\($t) \(.PkgName)\t\(.VulnerabilityID)\t\(.Severity)"),
          ((.Misconfigurations // [])[] | "\($t)\t\(.ID)\t\(.Severity)")' "$work/trivy.json"
      ;;
    npm-audit)
      local lock
      while IFS= read -r lock; do
        local d
        d="$(dirname "$lock")"
        # npm audit exits non-zero when it finds anything; the JSON is what counts.
        (cd "$dir/$d" && npm audit --omit=dev --json 2>/dev/null || true) |
          jq -r --arg d "$d" '.vulnerabilities // {} | to_entries[] | .value.via[]
            | objects | select(.severity == "high" or .severity == "critical")
            | "\($d) \(.name)\t\(.url)\t\(.severity)"'
      done < <(cd "$dir" && { [ -f webapp/package-lock.json ] && echo webapp/package-lock.json;
                              find plugins -name package-lock.json -not -path '*/node_modules/*' 2>/dev/null; } | sort)
      ;;
    govulncheck)
      local gv="$work/bin/govulncheck" mod
      [ -x "$gv" ] || GOBIN="$work/bin" go install "golang.org/x/vuln/cmd/govulncheck@$GOVULNCHECK_VERSION" >&2
      while IFS= read -r mod; do
        # server needs the go.work that joins it with server/public (make setup-go-work).
        if [ "$mod" = server ] && [ ! -f "$dir/server/go.work" ]; then
          (cd "$dir/server" && go work init . ./public)
        fi
        # -format json exits 0 with findings and non-zero only when the scan itself fails, so a
        # failed scan fails this step. Its stderr (build output) is not shown.
        if ! (cd "$dir/$mod" && "$gv" -format json ./... > "$work/gv.json" 2>/dev/null); then
          echo "govulncheck could not scan $mod (does it build?)" >&2; exit 2
        fi
        # Only vulnerabilities the code calls (a trace that reaches a function).
        jq -r --arg m "$mod" 'select(.finding) | .finding | select(.trace[0].function != null)
            | "\($m) \(.trace[0].module)\t\(.osv)\tcalled"' "$work/gv.json"
      done < <(cd "$dir" && { echo server; find plugins services -name go.mod -not -path '*/node_modules/*' \
                                -exec dirname {} \; 2>/dev/null; } | sort)
      ;;
    *) echo "unknown tool: $tool" >&2; exit 2 ;;
  esac | sort -u
}

summary() { if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then cat >> "$GITHUB_STEP_SUMMARY"; else cat >/dev/null; fi; }

findings "$PWD" > "$work/head.txt"
total=$(wc -l < "$work/head.txt")

if [ -z "$base" ]; then
  echo "$tool: $total finding(s) in the whole tree (report only; tracked in docs/security-debt.md)."
  cat "$work/head.txt"
  { echo "### $tool: $total finding(s), report only"; echo '```'; cat "$work/head.txt"; echo '```'; } | summary
  exit 0
fi

git worktree add --detach "$work/base" "$base" >/dev/null 2>&1
findings "$work/base" > "$work/base.txt"
comm -13 "$work/base.txt" "$work/head.txt" > "$work/new.txt"
new=$(wc -l < "$work/new.txt")
fixed=$(comm -23 "$work/base.txt" "$work/head.txt" | wc -l)

echo "$tool: $total finding(s) at head, $(wc -l < "$work/base.txt") at base ${base:0:10}; $new new, $fixed fixed."
if [ "$new" -gt 0 ]; then
  echo "New findings (location, id, severity):"
  sed 's/^/  /' "$work/new.txt"
  { echo "### $tool: $new new finding(s)"; echo '```'; cat "$work/new.txt"; echo '```'; } | summary
  echo "::error::$tool: this change adds $new HIGH/CRITICAL finding(s). Fix them, or ask a human to accept them in docs/security-debt.md."
  exit 1
fi
echo "$tool: no new findings." | tee >(summary) >/dev/null
