#!/bin/bash
# End-to-end check of the installed app against pmset -g assertions (read only). Leaves the app running and off.
set -uo pipefail
cd "$(dirname "$0")/.."
. scripts/common.sh
failures=0

check() { # check <name> <expected> <actual>
  if [ "$2" = "$3" ]; then echo "PASS  $1"; else echo "FAIL  $1: expected [$2], got [$3]"; failures=$((failures + 1)); fi
}
held() { # The assertion types that this app holds, sorted.
  pmset -g assertions | grep 'Keep Awake is on' | grep -oE 'PreventUserIdle(Display|System)Sleep' | sort | tr '\n' ' '
}
run() { # run <expected exit> <args...>
  local expected=$1 code; shift
  output=$(keepawake "$@" 2>&1); code=$?
  echo "\$ keepawake $*"; echo "$output" | sed 's/^/    /'
  check "exit code of: keepawake $*" "$expected" "$code"
}
both="PreventUserIdleDisplaySleep PreventUserIdleSystemSleep "

quit_app
run 0 status;        check "status does not open the app" "" "$(app_pids)"
run 0 status --json
run 0 off;           check "off does not open the app" "" "$(app_pids)"
run 0 off --json
run 0 on;            check "on opens the app and holds both assertions" "$both" "$(held)"
run 0 status --json
run 0 off;           check "off releases both" "" "$(held)"
run 0 on --json;     check "on --json holds both" "$both" "$(held)"
run 0 on --for 2h;   check "on --for while on still holds exactly two" "$both" "$(held)"
run 0 status
run 0 off --json;    check "off --json releases both" "" "$(held)"
run 0 toggle;        check "toggle turns on" "$both" "$(held)"
run 0 toggle --json; check "toggle turns off" "" "$(held)"
run 0 on --for 3s --json; check "3s timer holds both" "$both" "$(held)"
sleep 4
check "3s timer expired" "" "$(held)"
run 0 status
run 0 on --for 3s; run 0 on; sleep 4
check "a later on cancels the earlier timer" "$both" "$(held)"
quit_app
check "quitting while on releases both" "" "$(held)"
run 0 status
run 0 toggle --json; check "toggle opens the app and turns on" "$both" "$(held)"
kill -KILL $(app_pids); sleep 0.5
check "a killed app holds nothing" "" "$(held)"
run 0 status;        check "status with a stale socket does not open the app" "" "$(app_pids)"
run 0 on;            check "on recovers from a stale socket" "$both" "$(held)"
run 0 off
run 2 on --for 5
run 2 nap --json
run 2
run 0 --help
check "app is running" "1" "$(app_pids | wc -l | tr -d ' ')"
check "nothing is held at the end" "" "$(held)"
echo "$failures failure(s)"
[ "$failures" = 0 ]
