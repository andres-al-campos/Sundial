import Foundation
import AppKit

/// Auto mode: reads the room's light once a second and eases the monitor to
/// your level times the room before sunset and along the clock's slide after it
/// (brightness), the contrast that goes with it, and the clock's Night Shift. See
/// `RoomLight` for the rules.
///
/// Needs no presets. While the sensor gives no reading (lid closed, no sensor)
/// it keeps the last room it saw, or 100 lux before the first.
@MainActor
final class AutoController {
    private weak var state: AppState?
    private var controller: DDCController?
    private var timer: Timer?
    private var smoother = RoomLight.Smoother()
    private var lastTick: Date?
    private var missedReadings = 0

    /// What the monitor is being eased through, before rounding.
    private var shown: (brightness: Double, contrast: Double, nightShift: Double)?
    /// The last value written for each parameter, so only changes are sent.
    private var written: [String: Int] = [:]
    private var lastLogged = Date.distantPast
    private var lastRawLux: Double?
    /// Where the screen is falling from: the room's brightness at the handover,
    /// or what a drag chose. `at` and `evening` let a slide from a night slept
    /// through be told apart from tonight's. Saved, so a relaunch keeps a drag:
    /// kept only in memory, every install or login forgot the evening's hold and
    /// the screen jumped back up 2 to 3 times, to be dragged down again (18 times
    /// on 2026-11-07 to 09).
    private var slide: Slide? = Slide.saved() {
        didSet { if slide != oldValue { Slide.save(slide) } }
    }
    var heldSlide: Slide? { slide }

    struct Slide: Codable, Equatable {
        var minute: Int
        var at: Date
        var evening: Bool
        var brightness: Double
        var contrast: Double
        /// What sits above the slide and eases out: what a bright room had above the slide's
        /// start (gone by sunset, `RoomLight.handoverLeft`), or what a drag before sunset raised
        /// it by (`RoomLight.nudgeLeft`). Nil after any other drag: the slide runs from what you
        /// chose.
        var over: Double?
        var overContrast: Double?
        /// Minutes after the handover when you raised it; nil for the handover's own `over`.
        var overFrom: Double?
        var start: Double { brightness + (overFrom == nil ? over ?? 0 : 0) }

        /// Minutes since Night Shift started warming, to the second: by the minute the easing
        /// would move up to 5 points at a time.
        static func minutes(minute: Int, second: Int, schedule: RoomLight.WarmSchedule) -> Double {
            Double((minute - schedule.from + 24 * 60) % (24 * 60)) + Double(second) / 60
        }

        /// The slide alone, without what's easing out above it.
        func base(minute now: Int, schedule: RoomLight.WarmSchedule, night: (brightness: Double, contrast: Double)) -> (brightness: Double, contrast: Double, dark: Double) {
            let dark = RoomLight.eveningFraction(minuteOfDay: now, since: minute, schedule: schedule)
            // Past bedtime the night pair is the target outright, so a drag up to it isn't
            // pulled back to a dimmer start.
            if dark >= 1 { return (night.brightness, night.contrast, dark) }
            return (RoomLight.slid(brightness, toward: night.brightness, dark: dark),
                    RoomLight.slid(contrast, toward: night.contrast, dark: dark), dark)
        }

        func values(minute now: Int, second: Int, schedule: RoomLight.WarmSchedule, night: (brightness: Double, contrast: Double)) -> (brightness: Double, contrast: Double, dark: Double) {
            var v = base(minute: now, schedule: schedule, night: night)
            if v.dark < 1, let over {
                let t = Self.minutes(minute: now, second: second, schedule: schedule)
                let left = overFrom.map { RoomLight.nudgeLeft(minutesSince: t - $0, points: over) }
                    ?? RoomLight.handoverLeft(minutesSinceStart: t)
                v.brightness = min(v.brightness + over * left, 100)
                v.contrast = min(v.contrast + (overContrast ?? 0) * left, 100)
            }
            return v
        }

        /// The slide after a drag in the evening. Raised above the slide before sunset, it keeps
        /// the slide and eases back onto it: carried on all evening instead, the raise had to be
        /// undone after dark (both drags after sunset of 2026-12-19 to 25). Lowered, or after
        /// sunset, it runs on from what you chose, so the screen never brightens by itself at dusk.
        func dragged(brightness b: Double, contrast c: Double, at date: Date, minute now: Int, second: Int, schedule: RoomLight.WarmSchedule, night: (brightness: Double, contrast: Double)) -> Slide {
            let t = Self.minutes(minute: now, second: second, schedule: schedule)
            let under = base(minute: now, schedule: schedule, night: night)
            if evening, t < RoomLight.warmBeforeSunset, b > under.brightness - 0.5,
               b > under.brightness + 0.5 || c > under.contrast + 0.5 {
                var s = self
                s.over = b - under.brightness
                s.overContrast = c - under.contrast
                s.overFrom = t
                return s
            }
            return Slide(minute: now, at: date, evening: evening, brightness: b, contrast: c)
        }

        static var url: URL { AppState.supportDirectory.appendingPathComponent("auto-slide.json") }
        static func saved() -> Slide? {
            (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(Slide.self, from: $0) }
        }
        static func save(_ slide: Slide?) {
            if let slide, let data = try? JSONEncoder().encode(slide) {
                try? data.write(to: url, options: .atomic)
            } else {
                try? FileManager.default.removeItem(at: url)
            }
        }
    }
    /// The last brightness the room gave, so the evening starts from it and
    /// doesn't step.
    private var lastLit: (brightness: Double, at: Date)?
    /// Whether the last tick was in the evening, and how far along the slide it
    /// was, so a drag knows what it's setting.
    private var evening = false
    private var dark = 0.0
    /// Set on wake and login: the next reading starts a fresh average and the
    /// monitor goes straight to it. Easing 20 seconds from last night's
    /// screen to this morning's was "the 20 second thing again".
    private var snapOnNextReading = false

    /// Per-second limits on how fast the monitor moves: brightness and contrast
    /// cross their full range in 20 seconds, Night Shift in ~1.5 minutes.
    private static let maxStep = (brightness: 5.0, contrast: 5.0, nightShift: 1.0)
    /// How old the room's last brightness can be and still start the evening;
    /// older, Sundial wasn't watching at sunset.
    private static let handoverWindow: TimeInterval = 300
    /// Readings missed in a row before Auto says the sensor dropped out.
    private static let missesBeforeDropout = 3

    func start(state: AppState, controller: DDCController) {
        guard timer == nil else { return }
        self.state = state
        self.controller = controller
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification,
                     NSWorkspace.sessionDidBecomeActiveNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    guard let self else { return }
                    if self.slide?.evening == false { self.slide = nil }
                    self.logEvent("wake")
                    self.snapOnNextReading = true
                    self.forceApply()
                }
            }
        }
        // Traveling: the clock and the sun move to the new zone at once, not at
        // the next launch. Resetting the system zone updates every cached
        // `TimeZone.current` and `Calendar.current`, the schedule's included.
        NotificationCenter.default.addObserver(forName: .NSSystemTimeZoneDidChange, object: nil, queue: .main) { [weak self] _ in
            NSTimeZone.resetSystemTimeZone()
            Task { @MainActor in self?.forceApply() }
        }
        logEvent("start")
        tick()
    }

    /// Send every parameter on the next tick, whether or not it changed: after
    /// wake, a preview, or a mode switch the monitor may not show what was last
    /// written.
    func forceApply() {
        written = [:]
        tick()
    }

    /// Re-evaluate now rather than on the next tick.
    func refresh() {
        tick()
    }

    /// Brightness set by hand from Auto's slider: shown at once, and kept as
    /// the level for this room, so other rooms scale from it; after sunset or in
    /// the dark, see `RoomLight.dragTarget`. Saved and logged once, when the drag ends
    /// (`done`).
    func setBrightness(_ brightness: Int, done: Bool) {
        guard let state else { return }
        let lux = state.roomLux ?? RoomLight.referenceLux
        let target = RoomLight.dragTarget(lux: lux, evening: evening, fraction: dark)
        var contrast = RoomLight.contrast(brightness: Double(brightness), scale: state.autoContrastScale)
        switch target {
        case .day:
            state.dayLevel = RoomLight.level(forBrightness: Double(brightness), lux: lux)
        case .hold:
            hold(brightness: Double(brightness), contrast: contrast)
        case .nightPair:
            state.autoNightMinimum = Double(brightness)
            contrast = state.autoNightContrast
        }
        shown = (Double(brightness), contrast, shown?.nightShift ?? Double(state.autoNightShift))
        state.autoBrightness = brightness
        state.autoContrast = Int(contrast.rounded())
        dragUntil = done ? .distantPast : Date().addingTimeInterval(1)
        write("hardwareBrightness", brightness, final: done)
        write("hardwareContrast", Int(contrast.rounded()), final: done)
        if done {
            state.save()
            log(force: true, set: target == .day ? .brightness : target == .nightPair ? .nightMinimum : .hold)
        }
    }

    /// Contrast set by hand from Auto's slider: shown at once, and kept as the
    /// contrast for this brightness, so other brightnesses scale from it. Saved
    /// and logged once, when the drag ends (`done`).
    func setContrast(_ contrast: Int, done: Bool) {
        guard let state else { return }
        let brightness = shown?.brightness ?? Double(state.autoBrightness)
        let lux = state.roomLux ?? RoomLight.referenceLux
        var saved: Setting?
        switch RoomLight.dragTarget(lux: lux, evening: evening, fraction: dark) {
        case .day:
            if let k = RoomLight.savedContrastScale(forContrast: Double(contrast), brightness: brightness) {
                state.autoContrastScale = k
                saved = .contrast
            }
        case .hold:
            hold(brightness: brightness, contrast: Double(contrast))
            saved = .hold
        case .nightPair:
            state.autoNightContrast = Double(contrast)
            saved = .nightContrast
        }
        shown = (brightness, Double(contrast), shown?.nightShift ?? Double(state.autoNightShift))
        state.autoContrast = contrast
        dragUntil = done ? .distantPast : Date().addingTimeInterval(1)
        write("hardwareContrast", contrast, final: done)
        if done {
            state.save()
            log(force: true, set: saved)
        }
    }

    /// The slide to bedtime starts over from what was just chosen.
    private func hold(brightness: Double, contrast: Double) {
        let now = Date()
        let comps = Calendar.autoupdatingCurrent.dateComponents([.hour, .minute, .second], from: now)
        let minute = (comps.hour ?? 0) * 60 + (comps.minute ?? 0)
        if evening, let state, let slide, slide.evening {
            let next = slide.dragged(brightness: brightness, contrast: contrast, at: now, minute: minute, second: comps.second ?? 0,
                                     schedule: SunClock.schedule(on: now, bedtime: state.bedtime),
                                     night: (state.autoNightMinimum, state.autoNightContrast))
            self.slide = next
            if next.minute != minute { return }
        } else {
            slide = Slide(minute: minute, at: now, evening: evening, brightness: brightness, contrast: contrast)
        }
        dark = 0
    }

    // MARK: - Tick

    private func tick() {
        guard let state, let controller, state.isSetUp else { return }
        controller.displayName = state.displayName

        let now = Date()
        let dt = lastTick.map { now.timeIntervalSince($0) } ?? 1
        lastTick = now

        guard state.mode == .auto else {
            shown = nil
            written = [:]
            return
        }

        var snap = false
        if let raw = AmbientLightSensor.lux() {
            missedReadings = 0
            lastRawLux = raw
            if snapOnNextReading {
                smoother = RoomLight.Smoother()
                snapOnNextReading = false
                snap = true
            }
            state.roomLux = smoother.add(lux: raw, dt: dt)
            if !state.sensorReading { state.sensorReading = true }
        } else {
            missedReadings += 1
            lastRawLux = nil
            if missedReadings == Self.missesBeforeDropout {
                print("[Sundial] No room light reading (lid closed, sensor covered, or no sensor). Keeping the last room seen until it's back.")
                state.sensorReading = false
            }
        }

        // A preset preview owns the monitor until it ends.
        guard state.previewingPresetID == nil else { return }

        let lux = state.roomLux ?? RoomLight.referenceLux
        let comps = Calendar.autoupdatingCurrent.dateComponents([.hour, .minute, .second], from: now)
        let minute = (comps.hour ?? 0) * 60 + (comps.minute ?? 0)
        let schedule = SunClock.schedule(on: now, bedtime: state.bedtime)
        evening = RoomLight.isEvening(minuteOfDay: minute, schedule: schedule)
        let night = TimeInterval(RoomLight.eveningLength(schedule: schedule) * 60)
        if let s = slide, s.evening != evening || now.timeIntervalSince(s.at) >= night { slide = nil }
        var target = (brightness: 0.0, contrast: 0.0,
                      nightShift: RoomLight.nightShift(minuteOfDay: minute, schedule: schedule))
        if evening {
            if slide == nil {
                let seen = lastLit.flatMap { now.timeIntervalSince($0.at) < Self.handoverWindow ? $0.brightness : nil }
                let room = seen ?? RoomLight.brightness(level: state.dayLevel, lux: RoomLight.duskLux)
                let b = RoomLight.eveningStart(roomBrightness: room)
                let c = RoomLight.contrast(brightness: b, scale: state.autoContrastScale)
                slide = Slide(minute: schedule.from, at: now, evening: true, brightness: b, contrast: c,
                              over: room - b, overContrast: RoomLight.contrast(brightness: room, scale: state.autoContrastScale) - c)
            }
            let v = slide!.values(minute: minute, second: comps.second ?? 0, schedule: schedule,
                                  night: (state.autoNightMinimum, state.autoNightContrast))
            dark = v.dark
            target.brightness = v.brightness
            target.contrast = v.contrast
        } else {
            dark = 0
            if lux > RoomLight.floorLux { slide = nil }
            let lit = RoomLight.brightness(level: state.dayLevel, lux: lux)
            lastLit = (lit, now)
            target.brightness = slide?.brightness ?? lit
            target.contrast = slide?.contrast ?? RoomLight.contrast(brightness: lit, scale: state.autoContrastScale)
        }

        if snap { shown = nil }
        var s = shown ?? target
        s.brightness = RoomLight.step(s.brightness, toward: target.brightness, maxStep: Self.maxStep.brightness * dt)
        s.contrast = RoomLight.step(s.contrast, toward: target.contrast, maxStep: Self.maxStep.contrast * dt)
        s.nightShift = RoomLight.step(s.nightShift, toward: target.nightShift, maxStep: Self.maxStep.nightShift * dt)
        shown = s
        send(state)
        log(force: false, set: nil)
    }

    private func send(_ state: AppState) {
        // A drag sends its own values; the tick's would go as ones that stay, twice and slower.
        guard let s = shown, Date() >= dragUntil else { return }
        let b = Int(s.brightness.rounded()), c = Int(s.contrast.rounded()), n = Int(s.nightShift.rounded())
        if state.autoBrightness != b { state.autoBrightness = b }
        if state.autoContrast != c { state.autoContrast = c }
        if state.autoNightShift != n { state.autoNightShift = n }
        write("hardwareBrightness", b)
        write("hardwareContrast", c)
        write("nightShift", n)
    }

    /// Sends only each parameter's latest value: a drag gives a value every few milliseconds and a
    /// DDC write takes tens of them, so queueing every one left the monitor seconds behind the
    /// slider, playing back the whole drag. The schedule's sliders already kept only the last.
    private func write(_ param: String, _ value: Int, final: Bool = true) {
        guard let controller else { return }
        // A drag's last value usually matches the one sent quickly just before it, and still has
        // to go again as one that stays.
        if written[param] == value, settled.contains(param) || !final { return }
        written[param] = value
        if final { settled.insert(param) } else { settled.remove(param) }
        pending[param] = (value, final)
        guard !sending else { return }
        sending = true
        Task {
            while let param = Self.sendOrder.first(where: { pending[$0] != nil }), let next = pending.removeValue(forKey: param) {
                await controller.applySingle(param, value: next.value, final: next.final)
            }
            sending = false
        }
    }
    private var pending: [String: (value: Int, final: Bool)] = [:]
    private var settled: Set<String> = []
    /// A drag that ends without a release (the popup closed under it) lets the tick back in after a second.
    private var dragUntil = Date.distantPast
    private var sending = false
    private static let sendOrder = ["hardwareBrightness", "hardwareContrast", "nightShift"]

    // MARK: - Log

    /// One line a minute, and one whenever you set the brightness or contrast,
    /// so a few days of use show what you chose against how bright the room
    /// was. Kept next to config.json as room-log.csv.
    private enum Setting { case brightness, contrast, nightMinimum, nightContrast, hold }
    static var logURL: URL { AppState.supportDirectory.appendingPathComponent("room-log.csv") }

    private func log(force: Bool, set: Setting?) {
        guard let state, let s = shown else { return }
        let now = Date()
        guard force || now.timeIntervalSince(lastLogged) >= 60 else { return }
        lastLogged = now
        let stamp = ISO8601DateFormatter.string(from: now, timeZone: .current, formatOptions: [.withInternetDateTime])
        let fields = [
            stamp,
            lastRawLux.map { String(format: "%.1f", $0) } ?? "",
            state.roomLux.map { String(format: "%.1f", $0) } ?? "",
            String(Int(s.brightness.rounded())),
            String(Int(s.contrast.rounded())),
            String(Int(s.nightShift.rounded())),
            set == .brightness ? String(format: "%.1f", state.dayLevel) : "",
            set == .contrast ? String(format: "%.3f", state.autoContrastScale) : "",
            set == .nightMinimum ? String(format: "%.1f", state.autoNightMinimum) : "",
            String(format: "%.2f", dark),
            set == .nightContrast ? String(format: "%.1f", state.autoNightContrast) : "",
            set == .hold ? "1" : "",
            LightDay.logged(state.lampsRead, bulbs: state.lights ?? []),
            slide.map { String(format: "%.1f", $0.start) } ?? "",
            "",
        ]
        Self.append(fields)
    }

    /// A row with only the time and what happened: "start" when Sundial launches, "wake" when the
    /// Mac does. Fitting the evening needs them: a jump right after one is Sundial starting over,
    /// not its choice, and until 2026-11-10 that had to be guessed from `dark`.
    func logEvent(_ event: String) {
        let stamp = ISO8601DateFormatter.string(from: Date(), timeZone: .current, formatOptions: [.withInternetDateTime])
        Self.append([stamp] + Array(repeating: "", count: Self.columns.count - 2) + [event])
    }

    /// `slide_from` is the brightness the evening's fade started from, the fade's own start: an
    /// evening can be fitted without working it back out. Columns only ever go on the end, so older
    /// rows read the same.
    static let columns = ["time", "lux", "lux_avg", "brightness", "contrast", "night_shift", "level_set",
                          "contrast_scale_set", "night_minimum_set", "dark", "night_contrast_set", "dark_hold",
                          "lamps", "slide_from", "event"]

    private static func append(_ fields: [String]) {
        let fm = FileManager.default
        if !fm.fileExists(atPath: logURL.path) {
            fm.createFile(atPath: logURL.path, contents: Data((columns.joined(separator: ",") + "\n").utf8))
        }
        guard let handle = try? FileHandle(forWritingTo: logURL) else { return }
        defer { try? handle.close() }
        _ = try? handle.seekToEnd()
        try? handle.write(contentsOf: Data((fields.joined(separator: ",") + "\n").utf8))
    }
}
