#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
fixture="$(mktemp -d)"
trap 'rm -rf "$fixture"' EXIT
cat >"$fixture/uma.sh" <<'SCRIPT'
/bin/dd if=/dev/zero bs=1048576 count=2 2>/dev/null
/bin/dd if=/dev/zero bs=1048576 count=2 >&2 2>/dev/null
exit 7
SCRIPT
cat >"$fixture/Check.swift" <<'SWIFT'
import Foundation
@main struct Check {
    static func main() async throws {
        alarm(15)
        let result = try await ScriptRunner.run(arguments: [])
        precondition(result.output.utf8.count == 2097152)
        precondition(result.error.utf8.count == 2097152)
        precondition(result.status == 7)
        print("PASS: large stdout and stderr")
    }
}
SWIFT
xcrun swiftc Sources/UnmountAll/ScriptRunner.swift "$fixture/Check.swift" -o "$fixture/check"
(cd "$fixture" && ./check)
