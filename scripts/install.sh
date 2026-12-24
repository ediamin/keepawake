#!/bin/bash
# Builds, ad-hoc signs and installs Keep Awake for the current user. No sudo.
set -euo pipefail
cd "$(dirname "$0")/.."
. scripts/common.sh

bin_dir=""
for dir in "$HOME/.local/bin" "$HOME/bin"; do
  case ":$PATH:" in *":$dir:"*) [ -d "$dir" ] && [ -w "$dir" ] && { bin_dir=$dir; break; } ;; esac
done
[ -n "$bin_dir" ] || die "neither ~/.local/bin nor ~/bin is a writable folder on PATH"
link="$bin_dir/keepawake"
if [ -e "$link" ] || [ -L "$link" ]; then
  [ "$(readlink "$link")" = "$helper" ] || die "$link exists and is not this command"
fi
check_app_is_ours

swift build -c release
products=$(swift build -c release --show-bin-path)

stage=.build/stage/"Keep Awake.app"
rm -rf .build/stage
mkdir -p "$stage/Contents/MacOS" "$stage/Contents/Helpers"
cp "$products/KeepAwakeApp" "$stage/Contents/MacOS/KeepAwake"
cp "$products/keepawake" "$stage/Contents/Helpers/keepawake"
cp scripts/Info.plist "$stage/Contents/Info.plist"
codesign --force --sign - --identifier "$bundle_id.cli" "$stage/Contents/Helpers/keepawake"
codesign --force --sign - "$stage"
codesign --verify --strict --deep "$stage"

quit_app
mkdir -p "$HOME/Applications"
rm -rf "$app"
cp -R "$stage" "$app"
ln -sfn "$helper" "$link"
# Opens the app, proves that the command reaches it, and leaves it off.
"$link" on >/dev/null
"$link" off >/dev/null
echo "Installed $app"
echo "Linked $link"
