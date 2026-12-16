#!/bin/bash
# Install the verified bundle and both CLI aliases from the same build.
set -euo pipefail
root="$(cd "$(dirname "$0")" && pwd)"
app="$root/dist/UMA.app"
helper="$app/Contents/Resources/uma.sh"
bin="$HOME/.local/bin"
destinations=(/Applications/UMA.app "$bin/uma" "$bin/uma.sh")
names=(UMA.app uma uma.sh)

/usr/bin/codesign --verify --deep --strict "$app"
/usr/bin/cmp "$root/uma.sh" "$helper"
/bin/mkdir -p "$bin"
for dest in "${destinations[@]}"; do
    if [ -L "$dest" ]; then
        echo "Refusing to replace a symbolic link: $dest" >&2
        exit 1
    fi
done
if [ -e /Applications/UMA.app ]; then
    [ "$(/usr/bin/plutil -extract CFBundleIdentifier raw /Applications/UMA.app/Contents/Info.plist)" = ee.music.UMA ] || exit 1
fi
for dest in "$bin/uma" "$bin/uma.sh"; do
    [ ! -e "$dest" ] || [ -f "$dest" ] || exit 1
done

# Stage on each destination filesystem. Keep the old files until verification.
appStage="$(/usr/bin/mktemp -d /Applications/.uma.XXXXXX)"
cliStage=""
committed=false
finish() {
    local result=$? i dir dest name
    trap - EXIT HUP INT TERM
    for i in 2 1 0; do
        dir="$cliStage"
        if [ "$i" = 0 ]; then dir="$appStage"; fi
        [ -n "$dir" ] || continue
        dest="${destinations[$i]}"
        name="${names[$i]}"
        if [ "$committed" = false ] && [ -f "$dir/started-$name" ]; then
            if [ ! -e "$dir/$name" ] && [ -e "$dest" ]; then
                /bin/mv "$dest" "$dir/$name"
            fi
            if [ -e "$dir/old-$name" ]; then
                /bin/mv "$dir/old-$name" "$dest"
            fi
        fi
    done
    /bin/rm -rf "$appStage"
    if [ -n "$cliStage" ]; then /bin/rm -rf "$cliStage"; fi
    exit "$result"
}
trap finish EXIT
trap 'exit 1' HUP INT TERM
cliStage="$(/usr/bin/mktemp -d "$bin/.uma.XXXXXX")"
/usr/bin/ditto "$app" "$appStage/UMA.app"
for name in uma uma.sh; do
    /usr/bin/install -m 755 "$helper" "$cliStage/$name"
done
for i in 0 1 2; do
    dir="$cliStage"
    if [ "$i" = 0 ]; then dir="$appStage"; fi
    dest="${destinations[$i]}"
    name="${names[$i]}"
    : >"$dir/started-$name"
    if [ -e "$dest" ]; then /bin/mv "$dest" "$dir/old-$name"; fi
    /bin/mv "$dir/$name" "$dest"
done
/usr/bin/codesign --verify --deep --strict /Applications/UMA.app
for dest in "$bin/uma" "$bin/uma.sh"; do
    /usr/bin/cmp /Applications/UMA.app/Contents/Resources/uma.sh "$dest"
    "$dest" --help >/dev/null
done
committed=true
echo "Installed /Applications/UMA.app, $bin/uma and $bin/uma.sh"
