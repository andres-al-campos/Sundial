import AppKit
import SwiftUI

extension View {
    /// With Full Keyboard Access on, macOS gives a new window's first control the focus, and its
    /// ring sat on that control before anyone pressed a key: Recents' Keep menu, its first shot,
    /// the color wheel's first preset in Swatch, and Sundial's popup. A focus ring is for the keyboard, so a window or popover
    /// opens with nothing focused and the first Tab lands on its first control, ring and all.
    /// `.focusEffectDisabled()` hides the ring from Tab too.
    func nothingFocusedOnOpen() -> some View { background(NothingFocused()) }
}

private struct NothingFocused: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { Clearing() }
    func updateNSView(_ view: NSView, context: Context) {}

    final class Clearing: NSView {
        private var shown: NSKeyValueObservation?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            shown = nil
            guard let window else { return }
            clear()
            // A window that's closed and opened again keeps its views, and AppKit focuses its
            // first control again, so clear each time it's shown. Not on occlusion: that also
            // changes when another window covers this one, and would drop Tab's place.
            shown = window.observe(\.isVisible, options: [.new]) { [weak self] _, change in
                if change.newValue == true { DispatchQueue.main.async { self?.clear() } }
            }
        }

        // SwiftUI hands out the focus after the view lands in its window, so clear it after.
        // A view that kept the focus itself, to pass Tab on, broke the key view loop.
        private func clear() { DispatchQueue.main.async { [weak self] in self?.window?.makeFirstResponder(nil) } }
    }
}
