import AppKit

/// Where a request to quit came from, and so whether it quits Sundial or only closes its window.
/// Sundial's work goes on with the window shut, so the habitual ⌘Q and the Dock's Quit, which
/// arrive while the window is open, close the window. The popup's Quit Sundial quits for real, and
/// so does anything else (logout, `build.sh install`'s AppleScript quit, Activity Monitor), so
/// nothing that has to stop Sundial gets refused.
enum QuitRequest: Equatable {
    /// The popup's Quit Sundial button.
    case popup
    /// The app menu or ⌘Q: no Apple event behind it.
    case keyboard
    /// A quit Apple event the Dock sent, with no logout or shutdown reason.
    case dock
    /// Anything else.
    case other

    /// `event` is the Apple event being handled: nil when the quit came from the app's own menu.
    static func from(popup: Bool, event: NSAppleEventDescriptor?, sender: String?) -> QuitRequest {
        if popup { return .popup }
        guard let event else { return .keyboard }
        guard event.eventClass == kCoreEventClass, event.eventID == kAEQuitApplication,
              event.paramDescriptor(forKeyword: kAEQuitReason) == nil,
              sender == "com.apple.dock" else { return .other }
        return .dock
    }

    /// The bundle ID of the app that sent `event`. Only the Apple Event Manager fills in the sender's
    /// pid, so a test can't build an event that has one and passes the sender to `from` itself.
    static func sender(of event: NSAppleEventDescriptor?) -> String? {
        guard let pid = event?.attributeDescriptor(forKeyword: keySenderPIDAttr)?.int32Value else { return nil }
        return NSRunningApplication(processIdentifier: pid)?.bundleIdentifier
    }

    /// Whether this request closes the window and leaves Sundial running.
    func closesWindowInstead(windowOpen: Bool) -> Bool {
        windowOpen && (self == .keyboard || self == .dock)
    }
}
