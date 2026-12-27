#!/bin/bash
# Drive: an evening hold outlives a relaunch. The slide Auto falls from is saved, and a new
# AutoController, as after an install or a login, starts from it. No monitor, no sensor.
set -euo pipefail
cd "$(dirname "$0")/../.."

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/home/Library/Application Support/Sundial"

cat > "$work/main.swift" <<'SWIFT'
import Foundation

MainActor.assumeIsolated {
    guard AppState.supportDirectory.path.contains("/home/") else {
        print("✗ auto-hold: the test would write to the real config at \(AppState.supportDirectory.path). Run it through this script, which gives it a home of its own."); exit(1)
    }
    let held = AutoController.Slide(minute: 19 * 60 + 43, at: Date(), evening: true, brightness: 4, contrast: 11)
    AutoController.Slide.save(held)
    let relaunched = AutoController()
    guard relaunched.heldSlide == held else {
        print("✗ auto-hold: after a relaunch Auto starts from \(String(describing: relaunched.heldSlide)), not the hold at brightness 4. AutoController.slide has to start from Slide.saved(), or every install and login throws the evening's drag away and the screen jumps back up.")
        exit(1)
    }
    // The log marks a launch, with as many fields as the header, so a jump after one can be told
    // from Auto's choice.
    relaunched.logEvent("start")
    let log = ((try? String(contentsOf: AutoController.logURL, encoding: .utf8)) ?? "").split(separator: "\n").map { $0.split(separator: ",", omittingEmptySubsequences: false) }
    guard log.count == 2, log[0].map(String.init) == AutoController.columns, log[1].count == AutoController.columns.count, log[1].last == "start" else {
        print("✗ auto-hold: the room log after a launch is \(log.map { $0.joined(separator: ",") }); it should be the header with slide_from and event at the end, then a start row with a field for every column. See AutoController.logEvent.")
        exit(1)
    }
    // A raise before sunset eases back onto the slide; a lower or a later drag carries on.
    let sch = RoomLight.fittedSchedule, night = (brightness: 0.0, contrast: 0.0), from = sch.from
    let slide = AutoController.Slide(minute: from, at: Date(), evening: true, brightness: 30, contrast: 48)
    func drag(_ b: Double, at m: Int) -> AutoController.Slide {
        slide.dragged(brightness: b, contrast: b * 1.6, at: Date(), minute: from + m, second: 0, schedule: sch, night: night)
    }
    func at(_ s: AutoController.Slide, _ m: Int) -> Double { s.values(minute: from + m, second: 0, schedule: sch, night: night).brightness }
    func need(_ what: String, _ ok: Bool) {
        if !ok { print("✗ auto-hold: \(what). See AutoController.Slide.dragged and values."); exit(1) }
    }
    let raised = drag(45, at: 5)
    need("a raise before sunset isn't what you chose at that moment", abs(at(raised, 5) - 45) < 0.01)
    func extra(_ s: AutoController.Slide, _ m: Int) -> Double { at(s, m) - at(slide, m) }
    need("a raise doesn't hold at first", extra(raised, 7) > 0.97 * extra(raised, 5))
    need("a raise hasn't decayed back onto the slide an hour later", abs(extra(raised, 65)) < 0.5)
    for r in [raised, drag(95, at: 5)] {
        need("a raise comes back up, or falls more than a point a minute above the slide", (5..<120).allSatisfy { let d = extra(r, $0) - extra(r, $0 + 1); return d >= -0.01 && d <= 1.01 })
    }
    need("a raise just before sunset snaps back", extra(drag(45, at: 28), 33) > 0.9 * extra(drag(45, at: 28), 28))
    let lowered = drag(10, at: 5)
    need("a lower before sunset climbs back up", at(lowered, 30) < 10 && lowered.over == nil)
    need("a raise after sunset doesn't carry on", drag(45, at: 40).over == nil && at(drag(45, at: 40), 60) > at(slide, 60))
    AutoController.Slide.save(nil)
    guard AutoController().heldSlide == nil else {
        print("✗ auto-hold: a cleared slide came back after a relaunch. Slide.save(nil) should remove auto-slide.json.")
        exit(1)
    }
    exit(0)
}
SWIFT

sources=$(find src -name '*.swift' ! -name SundialApp.swift)
# shellcheck disable=SC2086
if ! swiftc -target arm64-apple-macos14 -o "$work/auto-hold" "$work/main.swift" $sources 2> "$work/err"; then
    echo "✗ auto-hold: the harness didn't compile. Update tests/drive/auto-hold.sh to match what changed:"
    grep "error:" "$work/err" | sed 's/^/    /' | head -20
    exit 1
fi
CFFIXED_USER_HOME="$work/home" "$work/auto-hold"
echo "✓ auto-hold: an evening hold is saved and a relaunched Auto starts from it, a raise before sunset decays back, and the room log marks the launch"
