#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
eval "$(sed -e '/^case "${1:-}" in/,$d' -e 's/^readonly MOUNT=.*/readonly MOUNT=fake_mount/' uma.sh)"
fake_mount() { return 0; }
media_snapshot() { printf 'disk1 0x1\ndisk2 0x2\n'; }
discover_disk_images() { emit_target image Image File /dev/disk2; }
discover_physical_disks() { emit_target physical Disk External disk1; }
discover_network_mounts() { return 0; }
run_action() {
    echo "$1" >>"$WORK_DIR/actions"
    [ "$1" != image ]
}
status=0
perform_all false false >"$WORK_DIR/results" || status=$?
[ "$status" = 1 ]
[ "$(cat "$WORK_DIR/actions")" = $'image\nphysical' ]
discover_physical_disks() { return 1; }
status=0
discover >"$WORK_DIR/list" 2>"$WORK_DIR/error" || status=$?
[ "$status" = 2 ]
grep -q image "$WORK_DIR/list"
grep -q 'Scan incomplete' "$WORK_DIR/error"
echo 'PASS: image first, aggregate failure and partial discovery'
