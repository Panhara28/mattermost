#!/usr/bin/env bash
# Shared helpers for the hooks. Source it; don't run it.
# json_field <filter>: reads hook JSON on stdin and prints one string field.
# Uses jq when installed, otherwise node (always present: the webapp needs it). Prints nothing on failure
# and returns non-zero, so callers can block to be safe.

json_field() {
  local path="$1" # dotted path, e.g. tool_input.command, with "a|b" meaning "a, or else b"
  if command -v jq >/dev/null 2>&1; then
    jq -r "$(printf '%s' "$path" | sed -E 's/([^|]+)/.\1/g; s/\|/ \/\/ /g') // \"\""
  elif command -v node >/dev/null 2>&1; then
    node -e '
      let s = ""; process.stdin.on("data", d => s += d).on("end", () => {
        const o = JSON.parse(s);
        for (const alt of process.argv[1].split("|")) {
          const v = alt.split(".").reduce((a, k) => (a == null ? a : a[k]), o);
          if (typeof v === "string" && v !== "") { process.stdout.write(v); return; }
        }
      });' "$path"
  else
    return 1
  fi
}
