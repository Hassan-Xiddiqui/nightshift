#!/usr/bin/env bash
# Validate a Nightshift tasks.json before a run.
# Checks: valid JSON, required fields per story, unique ids, deps reference real
# ids, and no dependency cycle (every story is eventually runnable).
# Usage: validate_tasks.sh [tasks.json]   (default: tasks.json)
set -uo pipefail

F="${1:-tasks.json}"
command -v jq >/dev/null || { echo "need jq"; exit 1; }
[ -f "$F" ] || { echo "FAIL: no file '$F'"; exit 1; }
jq empty "$F" 2>/dev/null || { echo "FAIL: '$F' is not valid JSON"; exit 1; }

errs=0
err() { echo "FAIL: $*"; errs=$((errs+1)); }

# .stories must be a non-empty array.
[ "$(jq '.stories | type' "$F")" = '"array"' ] || { err ".stories must be an array"; }
[ "$(jq '.stories | length' "$F")" -gt 0 ] 2>/dev/null || err ".stories is empty"

# autonomy, if present, must be one of the three tiers.
au=$(jq -r '.autonomy // "balanced"' "$F")
case "$au" in strict|balanced|autonomous) ;; *) err "autonomy '$au' not in strict|balanced|autonomous";; esac

# Per-story required fields.
miss=$(jq -r '
  .stories[] | select(
    (has("id")|not) or (has("title")|not) or (has("priority")|not)
    or (has("deps")|not) or (has("acceptance")|not) or (has("status")|not)
  ) | (.id // "?")' "$F")
[ -n "$miss" ] && err "stories missing required fields (id/title/priority/deps/acceptance/status): $(echo $miss|tr '\n' ' ')"

# Acceptance must be a non-empty array.
emptyacc=$(jq -r '.stories[] | select((.acceptance|type)!="array" or (.acceptance|length)==0) | .id' "$F")
[ -n "$emptyacc" ] && err "stories with empty/invalid acceptance: $(echo $emptyacc|tr '\n' ' ')"

# Unique ids.
dups=$(jq -r '[.stories[].id] | group_by(.) | map(select(length>1)|.[0]) | .[]' "$F")
[ -n "$dups" ] && err "duplicate ids: $(echo $dups|tr '\n' ' ')"

# Every dep must reference an existing id.
badrefs=$(jq -r '
  [.stories[].id] as $ids
  | .stories[] | .id as $i | (.deps // [])[] | select(. as $d | $ids|index($d)|not)
  | "\($i)->\(.)"' "$F")
[ -n "$badrefs" ] && err "deps referencing unknown ids: $(echo $badrefs|tr '\n' ' ')"

# Dependency cycle / unsatisfiable deps: simulate completing runnable stories.
blocked=$(jq -r '
  .stories as $s
  | reduce range(0; ($s|length)) as $_ (
      {done: [], pend: [$s[].id]};
      . as $st
      | ($s | map(select(.id as $i | $st.pend | index($i))
                  | select(((.deps//[]) - $st.done) | length == 0) | .id)) as $ready
      | {done: ($st.done + $ready), pend: ($st.pend - $ready)} )
  | if (.pend|length)==0 then "" else (.pend|join(",")) end' "$F")
[ -n "$blocked" ] && err "dependency cycle or unsatisfiable deps; never-runnable: $blocked"

if [ "$errs" -eq 0 ]; then
  n=$(jq '.stories|length' "$F")
  echo "OK: $F valid — $n stories, autonomy=$au, dependency order resolvable."
  exit 0
fi
echo "--- $errs problem(s) found in $F ---"
exit 1
