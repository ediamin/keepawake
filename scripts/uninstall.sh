#!/bin/bash
# Removes everything install.sh added.
set -euo pipefail
cd "$(dirname "$0")/.."
. scripts/common.sh

check_app_is_ours
quit_app
if [ -x "$app/Contents/MacOS/KeepAwake" ]; then
  "$app/Contents/MacOS/KeepAwake" --unregister-login-item || true
fi
for link in "$HOME/.local/bin/keepawake" "$HOME/bin/keepawake"; do
  if [ "$(readlink "$link" || true)" = "$helper" ]; then rm "$link"; fi
done
rm -rf "$app"
support="$HOME/Library/Application Support/KeepAwake"
rm -f "$support/control.sock" "$support/lock"
if [ -d "$support" ]; then rmdir "$support"; fi
echo "Keep Awake is removed"
