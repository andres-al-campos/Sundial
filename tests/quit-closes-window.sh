#!/bin/bash
# Test: ⌘Q and the Dock's Quit close the window while it's open; every other quit quits.
#
# Sundial's work goes on with the window shut, and ⌘Q is a habit, so it closes the window. Logout,
# `build.sh install`'s AppleScript quit and the popup's Quit Sundial still have to stop it. This
# builds the quit Apple events each sender sends and asks QuitRequest what each one does.

set -euo pipefail
cd "$(dirname "$0")/.."

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

cat > "$work/main.swift" <<'SWIFT'
import AppKit

func quitEvent(reason: OSType? = nil) -> NSAppleEventDescriptor {
    let e = NSAppleEventDescriptor(eventClass: kCoreEventClass, eventID: kAEQuitApplication,
                                   targetDescriptor: nil, returnID: AEReturnID(kAutoGenerateReturnID),
                                   transactionID: AETransactionID(kAnyTransactionID))
    if let reason { e.setParam(NSAppleEventDescriptor(enumCode: reason), forKeyword: kAEQuitReason) }
    return e
}
let dock = "com.apple.dock", script = "com.apple.ScriptEditor.id.osascript"

let cases: [(String, QuitRequest, Bool, Bool, String)] = [
    ("⌘Q with the window open", .from(popup: false, event: nil, sender: nil), true, true,
     "a quit with no Apple event is the app menu or ⌘Q"),
    ("⌘Q with the window shut", .from(popup: false, event: nil, sender: nil), false, false,
     "with no window to close, a quit quits"),
    ("the Dock's Quit", .from(popup: false, event: quitEvent(), sender: dock), true, true,
     "a quit event from com.apple.dock with no reason is the Dock's menu"),
    ("logout, sent by the Dock's process", .from(popup: false, event: quitEvent(reason: OSType(kAELogOut)), sender: dock), true, false,
     "a quit with a reason is a logout, restart or shutdown and must go through"),
    ("build.sh install's AppleScript quit", .from(popup: false, event: quitEvent(), sender: script), true, false,
     "only the Dock's quit event is held back; install has to be able to stop Sundial"),
    ("the popup's Quit Sundial", .from(popup: true, event: nil, sender: nil), true, false,
     "the popup's button is the way to really quit"),
]
var failed = false
for (name, request, windowOpen, closes, why) in cases where request.closesWindowInstead(windowOpen: windowOpen) != closes {
    print("✗ quit-closes-window: \(name) \(closes ? "quit Sundial" : "only closed the window"), read as .\(request). \(why); see src/control/QuitRequest.swift.")
    failed = true
}
exit(failed ? 1 : 0)
SWIFT

if ! swiftc -target arm64-apple-macos14 -o "$work/quit" "$work/main.swift" src/control/QuitRequest.swift 2> "$work/err"; then
    echo "✗ quit-closes-window: the test didn't compile. Update tests/quit-closes-window.sh to match src/control/QuitRequest.swift:"
    grep "error:" "$work/err" | sed 's/^/    /' | head -20
    exit 1
fi
"$work/quit"
echo "✓ quit-closes-window: ⌘Q and the Dock's Quit close the open window; logout, AppleScript and the popup's Quit quit"
