#!/bin/bash
# Exercise the CLI with fake devices only. Replace all system action commands.
set -eu
cd "$(dirname "$0")/.."
fixture="$(mktemp -d)"
trap 'rm -rf "$fixture"' EXIT
export LOG="$fixture/log"
: >"$LOG"
sed -e 's|^readonly DISKUTIL=.*|readonly DISKUTIL=fake_disk|' \
    -e 's|^readonly UMOUNT=.*|readonly UMOUNT=fake_disk|' \
    -e 's|^readonly MOUNT=.*|readonly MOUNT=fake_mount|' \
    -e 's|^readonly HDIUTIL=.*|readonly HDIUTIL=/usr/bin/false|' \
    -e 's|^readonly KILLALL=.*|readonly KILLALL=/usr/bin/false|' \
    -e '/^case "\${1:-}" in/,$d' uma.sh >"$fixture/uma"
cat >>"$fixture/uma" <<'MOCK'
fake_disk() { echo "$*" >>"$LOG"; }
fake_mount() { echo "//host/new on /Volumes/Test (smbfs, nodev)"; }
media_snapshot() { echo "disk77 ${CURRENT:-0x1}"; }
discover() {
    echo "disk77 0x1" >"$WORK_DIR/media"
    emit_target physical Test Disk disk77
    emit_target network Test Share /Volumes/Test $'smbfs\t//host/old'
}
MOCK
sed -n '/^case "\${1:-}" in/,$p' uma.sh >>"$fixture/uma"
cli() { /bin/bash "$fixture/uma" "$@"; }
cli --list | grep -q physical
cli --dry-run | grep -q dry-run
id="$(cli --list-machine | head -1 | cut -f2)"
[ -n "$id" ]
cli --force-machine physical disk77 stale | grep -q failure
CURRENT=0x2 cli --force-machine physical disk77 "$id" | grep -q failure
cli --force network /Volumes/Test | grep -q failure
CURRENT=0x2 cli --unmount-all | grep -q failure
[ -z "$(CURRENT=0x2 cli --auto 2>&1)" ]
[ ! -s "$LOG" ]
cli --force-machine physical disk77 "$id" | grep -q success
cli --unmount physical disk77 | grep -q success
[ "$(cat "$LOG")" = $'eject force disk77\neject disk77' ]
