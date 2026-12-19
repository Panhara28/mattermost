#!/usr/bin/env bash
# PostToolUse hook: appends every tool call to .claude/logs/audit.jsonl for traceability.
# Never blocks. Large fields are truncated, and obvious secret patterns are redacted.
# Requires: jq or node (skipped silently if neither is installed)
set -uo pipefail

ROOT="${CLAUDE_PROJECT_DIR:-.}"
LOG_DIR="${ROOT//\\//}/.claude/logs"
mkdir -p "$LOG_DIR" 2>/dev/null || exit 0

if command -v jq >/dev/null 2>&1; then
  jq -c '{
    ts: (now | todate),
    session: .session_id,
    tool: .tool_name,
    input: (.tool_input | tostring | .[0:500]
            | gsub("(?<k>(?i)api[_-]?key|token|secret|password|passwd)(?<s>[^A-Za-z0-9]{1,4})[A-Za-z0-9_./+=-]{6,}"; "\(.k)\(.s)***")
            | gsub("sk-ant-[A-Za-z0-9_-]+"; "sk-ant-***")
            | gsub("gh[pousr]_[A-Za-z0-9]{20,}"; "gh_***"))
  }' >> "$LOG_DIR/audit.jsonl" 2>/dev/null || true
elif command -v node >/dev/null 2>&1; then
  node -e '
    let s = ""; process.stdin.on("data", d => s += d).on("end", () => {
      try {
        const o = JSON.parse(s);
        const input = JSON.stringify(o.tool_input ?? null).slice(0, 500)
          .replace(/(api[_-]?key|token|secret|password|passwd)([^A-Za-z0-9]{1,4})[A-Za-z0-9_.\/+=-]{6,}/gi, "$1$2***")
          .replace(/sk-ant-[A-Za-z0-9_-]+/g, "sk-ant-***")
          .replace(/gh[pousr]_[A-Za-z0-9]{20,}/g, "gh_***");
        process.stdout.write(JSON.stringify({ts: new Date().toISOString(), session: o.session_id, tool: o.tool_name, input}) + "\n");
      } catch {}
    });' >> "$LOG_DIR/audit.jsonl" 2>/dev/null || true
fi

exit 0
