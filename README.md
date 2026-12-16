# UMA

`UMA` safely handles these mounted items on Apple silicon Macs running
macOS 26 or later:

- external physical disks, including USB, Thunderbolt, and memory cards;
- mounted disk images;
- AFP, SMB/CIFS, NFS/NFS4, WebDAV, SFTP, and FTP network shares;
- Mountain Duck cloud mounts, regardless of their underlying protocol;
- FUSE/macFUSE/osxfuse mounts;
- virtual-machine host shares using 9P, VirtioFS, Parallels, VMware, or
  VirtualBox filesystem types.

UMA intentionally lists only real, currently mounted filesystems. It does not
classify Finder history, bookmarks, sidebar entries, or empty `/Volumes`
directories as mounts and never offers to delete them. **Refresh Finder**
restarts Finder to clear stale display entries without altering files or mounts.

The first pass always uses a normal eject or unmount and continues
even when an individual operation fails. Only failed items remain in one list.
Each failed item gets its own **Force Eject** or **Force Unmount** button and a
**Leave Mounted** button. Force actions include a confirmation warning.

Each mounted item also has its own **Unmount** button. The first nine visible
rows use keyboard shortcuts **1–9** from either the number row or numeric
keypad. **U** activates **Unmount All**. After
a bulk unmount leaves only failures, the same keys activate each row's force
action and **U** activates **Force All**. Return/Enter are reserved for
dialog controls; all main-window actions are disabled while a confirmation
dialog is open.
Press **R** to rescan at any time when no unmount operation or confirmation is
in progress.
Press **F** to open the Refresh Finder confirmation.

All window actions are mirrored in the native macOS **Actions** menu. The menu
uses the same enabled states, confirmation dialogs, U/R/F/1–9 shortcuts, and
per-item Unmount, Force, and Leave Mounted actions as the window.

## Shell script

Make the scripts executable once:

```sh
chmod +x "uma.sh" "package_app.sh"
```

Safe inspection commands:

```sh
./uma.sh --list
./uma.sh --dry-run
```

Unmount everything supported:

```sh
./uma.sh --unmount-all
```

For unattended use, `uma --auto` attempts a normal unmount of every supported
item and exits without prompts, output, or error messages. It continues past
busy items, never uses force, and returns exit status 0 even if individual
unmounts or discovery fail. Items that cannot be unmounted stay mounted.

Force is intentionally limited to a target that the script can rediscover as
an allowed, currently mounted item:

```sh
./uma.sh --force physical disk4
./uma.sh --force image /dev/disk6
./uma.sh --force network "/Volumes/Share Name"
```

Install the standalone script for the current user (no administrator access
required):

```sh
mkdir -p "$HOME/.local/bin"
install -m 755 uma.sh "$HOME/.local/bin/uma.sh"
install -m 755 uma.sh "$HOME/.local/bin/uma"
```

With `$HOME/.local/bin` on your shell's `PATH`, run `uma`, `uma --help`,
or `uma --unmount-all` from any directory. Running `uma` or `uma.sh`
without arguments opens a numbered interactive mount menu. Enter one number
or several separated by commas to unmount those items, `0` to unmount all,
`r` to rescan, `f` to refresh Finder (with confirmation), or `q` to quit.
Failed items return in the menu marked
`FORCE`; choosing them again requests force-unmount confirmation. Other
selected items continue even if one fails. Use `uma --list` for a plain,
noninteractive list. For CLI-only updates, repeat the install commands. Packaging the app updates
both commands automatically. The app uses its own
bundled `uma.sh` and does not depend on the command-line installation.

## SwiftUI app

Open `UMA.xcodeproj` in Xcode to build and run the same native app from the
shared Swift sources. The project includes the shell helper and app icon as
bundle resources, targets Apple silicon, and uses `Config/Version.xcconfig` for
the same version and build numbers as the packaging script.

### Automatic local installation

Build and install the native arm64 app and both CLI commands:

```sh
./package_app.sh
```

Each successful `./package_app.sh` run installs `dist/UMA.app` in
`/Applications/UMA.app` and copies its bundled script to `~/.local/bin/uma`
and `~/.local/bin/uma.sh`. Run it as your regular user with write access to
`/Applications`. Reopen UMA if it was running. New terminal invocations use
the updated scripts immediately when `~/.local/bin` is on PATH.

The installer temporarily keeps the previous files for rollback, checks the
signature and both commands, then removes those backups. To retry installation
of the existing build without increasing the version, run `./install_app.sh`.
Xcode Build and Run alone leave installed copies unchanged.

The result is `dist/UMA.app`. It is ad-hoc signed for local use and has
a minimum system version of macOS 26.0. The app is not sandboxed because it
must inspect and unmount system volumes through Apple's command-line tools.
Each successful packaging run increments the existing app's patch version:
`1.0.1`, `1.0.2`, and so on. The app uses the project artwork in
`Assets/AppIconSource.png` to generate a complete macOS `.icns` icon.
The last successful version and build number are persisted in `VERSION` and
`BUILD_NUMBER`, so removing or moving the previous app cannot reset the count.

## Safety model

- Internal disks and the startup volume are never targets.
- Physical devices must be reported by `diskutil` as external and physical.
- Only physical devices with at least one mounted descendant are shown.
- Disk images must have a mounted system entity reported by `hdiutil`.
- CoreSimulator runtime disk images are excluded from discovery.
- Internal local filesystems, Time Machine snapshots, and automount entries
  are ignored.
- Force actions are never automatic.
- Network shares use `diskutil unmount`, with `umount` as a fallback if the
  same share remains mounted. Only explicit force actions pass `-f` to the
  fallback. Success is verified against the mount table before an item is
  removed from the app's list.

### CLI exit status

List and batch commands return 2 for an incomplete scan and still report known
items. A failed action or an unavailable mount list returns 1. Batch operations
try disk images before external disks and continue after individual failures.
Single-target commands report the outcome for that target. Invalid arguments
return 64. The unattended `--auto` mode remains silent and best effort.
