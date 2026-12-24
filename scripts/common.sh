# Shared by install.sh and uninstall.sh.
bundle_id="local.keep-awake"
app="$HOME/Applications/Keep Awake.app"
helper="$app/Contents/Helpers/keepawake"

die() { echo "error: $*" >&2; exit 1; }

# Never touch an app or command of the same name that is not ours.
check_app_is_ours() {
  [ -e "$app" ] || return 0
  [ "$(/usr/bin/plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist" 2>/dev/null)" = "$bundle_id" ] ||
    die "$app exists and is not this app"
}

app_pids() { pgrep -U "$(id -u)" -f "^$app/Contents/MacOS/KeepAwake" || true; }

quit_app() {
  local pids
  pids=$(app_pids)
  [ -n "$pids" ] || return 0
  kill -TERM $pids
  for _ in $(seq 50); do
    [ -n "$(app_pids)" ] || return 0
    sleep 0.1
  done
  die "Keep Awake did not quit"
}
