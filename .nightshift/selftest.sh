#!/usr/bin/env bash
# Nightshift regression suite — exercises every engine feature against the mock
# (no quota) in throwaway repos and asserts outcomes. Exit 0 = all green.
# Usage: .nightshift/selftest.sh
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"   # the .nightshift dir under test
command -v jq >/dev/null || { echo "need jq"; exit 1; }
command -v git >/dev/null || { echo "need git"; exit 1; }

PASS=0; FAIL=0
ok()  { echo "  PASS: $1"; PASS=$((PASS+1)); }
bad() { echo "  FAIL: $1"; FAIL=$((FAIL+1)); }
eq()  { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (got '$2' want '$3')"; fi; }
TMP_ROOT=$(mktemp -d); trap 'rm -rf "$TMP_ROOT"' EXIT

# Make a throwaway repo on branch 'work' with the engine scripts committed.
mkproj() {
  local d; d=$(mktemp -d -p "$TMP_ROOT")
  cp "$SELF_DIR"/nightshift.sh "$SELF_DIR"/mock_claude.sh "$SELF_DIR"/summary.sh "$SELF_DIR"/validate_tasks.sh "$d"/
  ( cd "$d" && git init -q -b work && git config user.email t@t.t && git config user.name t \
    && chmod +x ./*.sh && printf 'x\n' > seed && git add seed ./*.sh && git commit -q -m init \
    && git branch main HEAD ) >/dev/null 2>&1
  echo "$d"
}
one='{"stories":[{"id":"1","title":"%s","priority":1,"deps":[],"acceptance":["x"],"status":"pending","attempts":0,"commit":null}]}'

echo "== 1. branch guard (refuse on master) =="
d=$(mkproj); ( cd "$d" && git switch -q -c master && printf "$one" t > tasks.json && git add tasks.json && git commit -q -m t \
  && CLAUDE_CMD=./mock_claude.sh ./nightshift.sh >/dev/null 2>&1; echo $? > rc )
eq "refuse on master, exit 1" "$(cat "$d/rc")" "1"

echo "== 2. dirty-baseline guard =="
d=$(mkproj); ( cd "$d" && git switch -q -c run && printf "$one" t > tasks.json && git add tasks.json && git commit -q -m t \
  && echo dirty > uncommitted.txt && CLAUDE_CMD=./mock_claude.sh ./nightshift.sh >/dev/null 2>&1; echo $? > rc )
eq "refuse dirty tree, exit 1" "$(cat "$d/rc")" "1"

echo "== 3. normal 2-task dependency order =="
d=$(mkproj); ( cd "$d" && git switch -q -c run \
  && printf '%s' '{"stories":[{"id":"1","title":"a","priority":1,"deps":[],"acceptance":["x"],"status":"pending","attempts":0,"commit":null},{"id":"2","title":"b","priority":2,"deps":["1"],"acceptance":["x"],"status":"pending","attempts":0,"commit":null}]}' > tasks.json \
  && git add tasks.json && git commit -q -m t && CLAUDE_CMD=./mock_claude.sh ./nightshift.sh >/dev/null 2>&1 )
eq "task1 done"      "$(jq -r '.stories[]|select(.id=="1")|.status' "$d/tasks.json")" "done"
eq "task2 done"      "$(jq -r '.stories[]|select(.id=="2")|.status' "$d/tasks.json")" "done"
eq "two work commits" "$(cd "$d" && git log --oneline | grep -c 'nightshift: task')" "2"

echo "== 4. no-op guard (no change -> defer, not done) =="
d=$(mkproj); ( cd "$d" && git switch -q -c run && printf "$one" noop > tasks.json && git add tasks.json && git commit -q -m t \
  && MOCK_NOOP=1 MAX_ATTEMPTS=1 CLAUDE_CMD=./mock_claude.sh ./nightshift.sh >/dev/null 2>&1 )
eq "no-op deferred" "$(jq -r '.stories[0].status' "$d/tasks.json")" "deferred"
eq "no work commit" "$(cd "$d" && git log --oneline | grep -c 'nightshift: task')" "0"

echo "== 5. secret deny (.env touched -> defer, never committed) =="
d=$(mkproj); ( cd "$d" && git switch -q -c run && printf "$one" sec > tasks.json && git add tasks.json && git commit -q -m t \
  && MOCK_SECRET=1 MAX_ATTEMPTS=1 CLAUDE_CMD=./mock_claude.sh ./nightshift.sh >/dev/null 2>&1 )
eq "secret task deferred" "$(jq -r '.stories[0].status' "$d/tasks.json")" "deferred"
eq ".env never committed" "$(cd "$d" && git log --all --oneline -- .env | wc -l | tr -d ' ')" "0"

echo "== 6. test gate (failing tests -> defer) =="
d=$(mkproj); ( cd "$d" && git switch -q -c run && printf "$one" tg > tasks.json && git add tasks.json && git commit -q -m t \
  && TEST_CMD='false' MAX_ATTEMPTS=1 CLAUDE_CMD=./mock_claude.sh ./nightshift.sh >/dev/null 2>&1 )
eq "failing-test task deferred" "$(jq -r '.stories[0].status' "$d/tasks.json")" "deferred"

echo "== 7. retry then defer (MAX_ATTEMPTS=2) =="
d=$(mkproj); ( cd "$d" && git switch -q -c run && printf "$one" 'x [fail]' > tasks.json && git add tasks.json && git commit -q -m t \
  && MAX_ATTEMPTS=2 CLAUDE_CMD=./mock_claude.sh ./nightshift.sh >/dev/null 2>&1 )
eq "deferred after retries" "$(jq -r '.stories[0].status' "$d/tasks.json")" "deferred"
eq "attempts incremented to 2" "$(jq -r '.stories[0].attempts' "$d/tasks.json")" "2"

echo "== 8. circuit breaker (3 fails, MAX_ATTEMPTS=1, CIRCUIT_MAX=3 -> halt exit 2) =="
d=$(mkproj); ( cd "$d" && git switch -q -c run \
  && printf '%s' '{"stories":[{"id":"1","title":"a [fail]","priority":1,"deps":[],"acceptance":["x"],"status":"pending","attempts":0,"commit":null},{"id":"2","title":"b [fail]","priority":2,"deps":[],"acceptance":["x"],"status":"pending","attempts":0,"commit":null},{"id":"3","title":"c [fail]","priority":3,"deps":[],"acceptance":["x"],"status":"pending","attempts":0,"commit":null}]}' > tasks.json \
  && git add tasks.json && git commit -q -m t \
  && MAX_ATTEMPTS=1 CIRCUIT_MAX=3 CLAUDE_CMD=./mock_claude.sh ./nightshift.sh >/dev/null 2>&1; echo $? > rc )
eq "breaker halts, exit 2" "$(cat "$d/rc")" "2"

echo "== 9. 5h-limit pause/resume (real-style string) =="
rm -f "${TMPDIR:-/tmp}/ns_mock_limit_done"
d=$(mkproj); ( cd "$d" && git switch -q -c run && printf "$one" 'limited once' > tasks.json && git add tasks.json && git commit -q -m t \
  && MOCK_LIMIT=1 RESET_WAIT=1 CLAUDE_CMD=./mock_claude.sh ./nightshift.sh >/dev/null 2>&1 )
eq "resumed task done"        "$(jq -r '.stories[0].status' "$d/tasks.json")" "done"
eq "limit NOT counted as fail" "$(jq -r '.stories[0].attempts' "$d/tasks.json")" "0"
rm -f "${TMPDIR:-/tmp}/ns_mock_limit_done"

echo "== 10. observability: SUMMARY/STATUS/QUESTIONS/log from mixed run =="
d=$(mkproj); ( cd "$d" && git switch -q -c run \
  && printf '%s' '{"stories":[{"id":"1","title":"good","priority":1,"deps":[],"acceptance":["x"],"status":"pending","attempts":0,"commit":null},{"id":"2","title":"bad [fail]","priority":2,"deps":[],"acceptance":["x"],"status":"pending","attempts":0,"commit":null}]}' > tasks.json \
  && git add tasks.json && git commit -q -m t && git branch -f main HEAD \
  && MAX_ATTEMPTS=1 CLAUDE_CMD=./mock_claude.sh ./nightshift.sh >/dev/null 2>&1 )
[ -f "$d/SUMMARY.md" ]  && ok "SUMMARY.md written"  || bad "SUMMARY.md missing"
[ -f "$d/STATUS.md" ]   && ok "STATUS.md written"   || bad "STATUS.md missing"
[ -f "$d/QUESTIONS.md" ] && ok "QUESTIONS.md written" || bad "QUESTIONS.md missing"
ls "$d"/.nightshift/logs/run-*.log >/dev/null 2>&1 && ok "run log written" || bad "run log missing"
grep -q 'bad \[fail\]' "$d/QUESTIONS.md" 2>/dev/null && ok "QUESTIONS lists deferred task" || bad "QUESTIONS missing deferred task"
grep -q 'split' "$d/QUESTIONS.md" 2>/dev/null && ok "QUESTIONS suggests split" || bad "QUESTIONS missing suggestion"

echo "== 11. validate_tasks.sh =="
vd="$TMP_ROOT/val"; mkdir -p "$vd"
printf '%s' '{"stories":[{"id":"1","title":"a","priority":1,"deps":[],"acceptance":["x"],"status":"pending","attempts":0,"commit":null}]}' > "$vd/ok.json"
printf '%s' '{"stories":[{"id":"1","title":"a","priority":1,"deps":["2"],"acceptance":["x"],"status":"pending","attempts":0,"commit":null},{"id":"2","title":"b","priority":2,"deps":["1"],"acceptance":["x"],"status":"pending","attempts":0,"commit":null}]}' > "$vd/cycle.json"
printf '%s' '{"stories":[{"id":"1","title":"a","priority":1,"deps":["99"],"acceptance":["x"],"status":"pending","attempts":0,"commit":null}]}' > "$vd/badref.json"
"$SELF_DIR/validate_tasks.sh" "$vd/ok.json"     >/dev/null 2>&1; eq "validator: ok -> 0"     "$?" "0"
"$SELF_DIR/validate_tasks.sh" "$vd/cycle.json"  >/dev/null 2>&1; eq "validator: cycle -> 1"  "$?" "1"
"$SELF_DIR/validate_tasks.sh" "$vd/badref.json" >/dev/null 2>&1; eq "validator: badref -> 1" "$?" "1"

echo "== 12. LIMIT_PATTERN match/no-match =="
unset LIMIT_PATTERN
eval "$(grep -m1 '^LIMIT_PATTERN=' "$SELF_DIR/nightshift.sh")"
m(){ printf '%s' "$2" | grep -qiE "$LIMIT_PATTERN" && r=1 || r=0; eq "$1" "$r" "$3"; }
m "matches 'usage limit reached'"  "Claude usage limit reached ∙ resets in 2h" 1
m "matches '5-hour session limit'" "You've reached your 5-hour session limit"  1
m "matches 'out of usage credits'" "You're out of usage credits"               1
m "ignores transient 429"          "429 Rate Limited"                          0
m "ignores benign output"          "Done. Created src/foo.js"                  0

echo "== 13. installer + config-driven run (no env vars but mock) =="
host=$(mktemp -d -p "$TMP_ROOT")
( cd "$host" && git init -q && git config user.email t@t.t && git config user.name t \
  && printf 'hi\n' > README.md && git add README.md && git commit -q -m init ) >/dev/null 2>&1
"$SELF_DIR/install.sh" "$host" >/dev/null 2>&1; eq "install.sh exit 0" "$?" "0"
[ -f "$host/.nightshift/config" ] && ok "config seeded" || bad "config missing"
[ -f "$host/.nightshift/RULES.md" ] && ok "RULES.md seeded" || bad "RULES.md missing"
( cd "$host" && sed -i 's/^TEST_CMD=.*/TEST_CMD="true"/' .nightshift/config \
  && printf '%s' '{"stories":[{"id":"1","title":"x","priority":1,"deps":[],"acceptance":["x"],"status":"pending","attempts":0,"commit":null}]}' > .nightshift/tasks.json \
  && git add .gitignore .nightshift && git commit -q -m setup && git switch -q -c nightshift/test \
  && CLAUDE_CMD=.nightshift/mock_claude.sh ./.nightshift/nightshift.sh >/dev/null 2>&1 )
eq "config-driven run: task done (no env vars)" "$(jq -r '.stories[0].status' "$host/.nightshift/tasks.json")" "done"

echo
echo "================ RESULT: $PASS passed, $FAIL failed ================"
[ "$FAIL" -eq 0 ]
