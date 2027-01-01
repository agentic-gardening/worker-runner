#!/usr/bin/env bash
# Writes $OUT/result.json from Claude's output, and $OUT/change.patch from the work folder.
# Runs on the runner, next to credentials: the work folder was writable by untrusted code.
# Env: KIND, WORK, PRISTINE, OUT, LOGS
set -euo pipefail

max_patch_bytes=$((5 * 1024 * 1024))

jq -R -n --arg kind "$KIND" '
  [inputs | fromjson? | select(type == "object" and .type == "result")] | last as $r
  | (($r.result // "") | tostring) as $text
  | (($r.errors // []) | tostring) as $errors
  | {
      kind: $kind,
      status: (
        if $r == null then "failed"
        elif $r.is_error == true and (($r.api_error_status? == 429)
             or ($text | test("\\b429\\b|rate.?limit|quota|RESOURCE_EXHAUSTED|overloaded"; "i"))) then "quota"
        elif $r.is_error == true or ($r.structured_output | type) != "object" then "failed"
        else "ok" end),
      error: (if $r == null then "Claude stopped without a result (timeout or crash)"
              elif $r.is_error == true or ($r.structured_output | type) != "object"
              then "\($r.subtype): \(if $text != "" then $text else $errors end)"[0:1000] else "" end),
      cost_usd: ($r.total_cost_usd // 0),
      turns: ($r.num_turns // 0),
      output: ($r.structured_output // null)
    }' < <(cat "$LOGS/claude-output.jsonl" 2>/dev/null || true) > "$OUT/result.json"

if [[ "$KIND" != plan ]]; then
  target="$WORK/target"
  if [[ -L "$target" || ! -d "$target" ]]; then echo "::error::target/ was replaced"; exit 1; fi
  # git reads the config of nested repositories, which can name programs to run: remove them all, and use the
  # clone made before the sandbox started.
  find "$target" -name .git -prune -exec rm -rf {} +
  git() { command git --git-dir="$PRISTINE/.git" --work-tree="$target" "$@"; }
  git add -A
  git diff --cached --binary --no-ext-diff --no-textconv HEAD > "$OUT/change.patch"
  if (( $(wc -c < "$OUT/change.patch") > max_patch_bytes )); then
    rm "$OUT/change.patch"
    jq '.status = "failed" | .error = "The patch is larger than 5 MB"' "$OUT/result.json" > "$OUT/r" && mv "$OUT/r" "$OUT/result.json"
  fi
  jq --arg sha "$(cat "$OUT/base_sha")" '.base_sha = $sha' "$OUT/result.json" > "$OUT/r" && mv "$OUT/r" "$OUT/result.json"
fi
jq 'del(.output.body?)' "$OUT/result.json"
