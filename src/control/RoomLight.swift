import Foundation

/// The decisions Auto mode makes, kept free of the sensor, the monitor and the
/// UI so they can be checked with plain numbers (`tests/drive/room-light.sh`).
///
/// One number is yours, the level: how bright you like the screen. Before
/// sunset the room's light multiplies it; after sunset the clock takes it to the
/// night pair, because by then the sensor is reading the lamps Sundial is
/// dimming. Contrast follows brightness, and Night Shift follows the clock. None
/// of it needs presets.
enum RoomLight {
    // MARK: - Brightness

    /// The room's light that the level is stated at: at 100 lux, brightness is
    /// the level itself.
    static let referenceLux = 100.0
    /// How strongly the room moves brightness. 0.5 is a square root: four times
    /// the light gives twice the brightness. Fitted to the 13 settled drags made
    /// before sunset from 2026-10-27 to 11-01 (0.51, 25 to 470 lux). The fourth
    /// root it replaces was fitted to evening drags in dim rooms, which the clock
    /// handles now.
    static let exponent = 0.5
    /// Readings below this count as this: under about 0.1 lux the sensor reads
    /// 0, so lower isn't darker, only unmeasured.
    static let floorLux = 0.1

    /// The level those drags fit: 30.4.
    static let defaultLevel = 30.0
    /// The room assumed at sunset when Sundial didn't see it (asleep, or Schedule
    /// was on): the median at the handover over the first seven days of the log.
    static let duskLux = 38.0

    /// The room's multiplier on your level: 1 at 100 lux.
    static func factor(lux: Double) -> Double {
        pow(max(lux, floorLux) / referenceLux, exponent)
    }

    /// The monitor's darkest, brightness 0 and contrast 0, is a level of 0, in
    /// any room.
    static func brightness(level: Double, lux: Double) -> Double {
        clamp(level * factor(lux: lux))
    }

    /// The level that gives `brightness` in this room: what a drag of the
    /// Brightness slider saves, so the choice carries to every other room.
    static func level(forBrightness brightness: Double, lux: Double) -> Double {
        brightness / factor(lux: lux)
    }

    // MARK: - Contrast

    /// Contrast is a multiple of brightness, so brightness 0 is contrast 0 too,
    /// the monitor's darkest. Dragging Contrast sets the multiple. The golden
    /// ratio to start: π (from four days of drags, 2026-10-26 to 30) felt too
    /// strong from the slide's start to full dark, and pinned contrast at 100
    /// from brightness 32 up; √2, from the presets' line, was too flat.
    static let defaultContrastScale = (1 + 5.0.squareRoot()) / 2

    static func contrast(brightness: Double, scale: Double = defaultContrastScale) -> Double {
        clamp(scale * brightness)
    }

    /// The multiple that gives `contrast` at `brightness`: what a drag of the
    /// Contrast slider saves. At brightness 0 every multiple gives 0, so it's
    /// worked out as if brightness were 1.
    static func contrastScale(forContrast contrast: Double, brightness: Double) -> Double {
        contrast / max(brightness, 1)
    }

    /// The multiple a Contrast drag saves, or nil where none can be read off:
    /// below brightness 1 every multiple gives 0, and taking the drag as a
    /// multiple there turned a nudge to contrast 1 into "one to one" all the
    /// next day (2026-10-31).
    static func savedContrastScale(forContrast contrast: Double, brightness: Double) -> Double? {
        brightness >= 1 ? contrast / brightness : nil
    }

    // MARK: - The evening

    /// Where the evening ends up by bedtime: the brightness most nights of
    /// 2026-10-26 to 30 were dragged down to (1 on six nights of seven). A drag
    /// after bedtime sets it.
    static let defaultNightMinimum = 1.0
    /// The contrast with it: 3-4 with brightness 1 on those nights, and 3 with
    /// brightness 0, so not a multiple (which would make it 0). A drag after
    /// bedtime sets it.
    static let defaultNightContrast = 3.0

    /// The evening is Night Shift's hours, where the lamps run from Twilight to
    /// DuskLight. The sensor reads those lamps then, so lux can't say what the
    /// natural light is doing.
    static func isEvening(minuteOfDay m: Int, schedule s: WarmSchedule) -> Bool {
        (m - s.from + 2 * 24 * 60) % (24 * 60) < eveningLength(schedule: s)
    }

    /// Minutes from Night Shift's start to its end.
    static func eveningLength(schedule s: WarmSchedule) -> Int {
        (s.off - s.from + 2 * 24 * 60) % (24 * 60)
    }

    /// How far the screen has gone from where the slide started to the night
    /// pair: 0 to 1. From `since` (minutes after midnight) to bedtime along
    /// `eveningCurve`, scaled to arrive at bedtime, then 1 until Night Shift turns
    /// off; outside Night Shift's hours, 0.
    static func eveningFraction(minuteOfDay m: Int, since d: Int, schedule s: WarmSchedule) -> Double {
        let day = 24 * 60
        func night(_ x: Int) -> Int { (x - s.from + 2 * day) % day }
        let now = night(m), bed = s.full - s.from, off = eveningLength(schedule: s)
        guard now < off else { return 0 }
        if now >= bed { return 1 }
        // A start from before the evening began counts from its start.
        let since = night(d) > now ? 0 : night(d)
        let curve = { (n: Int) in eveningCurve(minutesFromSunset: Double(n) - warmBeforeSunset) }
        return (curve(since) - curve(now)) / (curve(since) - curve(bed))
    }

    /// The evening's brightness, by minutes from sunset: a step shaped like the
    /// sun going (26.9, centered 2 minutes before sunset), plus the room after
    /// dark (9.5, halving every 87 minutes). Least squares on the median of your
    /// drags, 2026-11-10 to 12-04 (16 nights, rms 0.6). A single fade halving
    /// every 60 minutes, the curve before it, started too low and stayed 1 to 3
    /// over you from 30 minutes after sunset to 2 hours: you dropped fast while the
    /// daylight went, then slowly once the room was lamps (the sensor read dark at
    /// a median of +60 min).
    static func eveningCurve(minutesFromSunset x: Double) -> Double {
        26.9 / (1 + exp((x + 2) / 22.8)) + 9.5 * pow(2, -x / 87.4)
    }

    /// The highest the slide starts: the curve where Night Shift starts warming.
    /// The room's brightness then went to 46 to 100 on sunny days, and you dragged
    /// it down at once (to 28 to 44, 18 of 20 twilight drags on 11-25 to 12-04).
    /// A dimmer room starts lower, so the screen never jumps up at dusk.
    static var eveningStartCeiling: Double { eveningCurve(minutesFromSunset: -warmBeforeSunset) }

    /// Where the slide starts: the room's brightness at the handover, no higher than the ceiling.
    /// What a brighter room had above it eases out by `handoverLeft`.
    static func eveningStart(roomBrightness b: Double) -> Double { min(b, eveningStartCeiling) }

    /// How much is left of what the room had above the ceiling, 1 at the handover to 0 at sunset,
    /// fast first. Dropping it at once took the screen from 82 to 33 in a minute while the room
    /// still read 514 lux (2026-12-24). Against the 24 brightnesses you set in that half hour on
    /// bright evenings, this misses by 6.6 on average, a straight line by 7.4 and the drop by 10.0.
    static func handoverLeft(minutesSinceStart m: Double) -> Double {
        pow(1 - min(max(m / warmBeforeSunset, 0), 1), 2)
    }

    /// How much is left of a raise made before sunset, `m` minutes after it: (1 + m/τ)e^(−m/τ),
    /// which holds what you set at first, then decays exponentially. A plain exponential falls
    /// fastest the moment you let go, while you're watching. τ is 10 minutes, a guess the log
    /// can't yet check, and longer for a raise over 27 points, so it never falls more than a
    /// point a minute (the steepest is points/(τ·e)).
    static func nudgeLeft(minutesSince m: Double, points: Double) -> Double {
        let tau = max(10, points / exp(1))
        let x = max(m, 0) / tau
        return (1 + x) * exp(-x)
    }

    /// A value `dark` of the way to its night value, never up to it when it's
    /// already lower.
    static func slid(_ value: Double, toward night: Double, dark: Double) -> Double {
        value + (min(night, value) - value) * min(max(dark, 0), 1)
    }

    /// What a drag sets. Only a lit room before sunset says anything about the
    /// day: brightness 1 at 0 lux worked back to a level of 5.6, and each morning
    /// opened at a fifth of what it should (2026-10-27 to 11-01). So a drag in the
    /// evening holds for that evening, a drag after bedtime sets the night pair,
    /// and a drag in a dark daytime room holds until the room is lit.
    enum DragTarget { case day, hold, nightPair }
    static func dragTarget(lux: Double, evening: Bool, fraction: Double) -> DragTarget {
        if evening { return fraction >= 1 ? .nightPair : .hold }
        return lux > floorLux ? .day : .hold
    }

    // MARK: - Night Shift

    /// When Night Shift warms, in minutes after midnight: off until `from`,
    /// rising evenly to full at `full` (past 1440 is after midnight), full until
    /// `off`, then off.
    struct WarmSchedule: Equatable {
        var from: Int
        var full: Int
        var off: Int
    }

    /// Fitted to the presets' evening values (31% at 7:17 PM, 42% at 8:07, 67%
    /// at 10:17, 100% at 11:57; R² 0.98): off until 5:13 PM, rising ~15% an hour
    /// to full at midnight, full until 6:30 AM. The fit said 12:11 AM; midnight
    /// is plainer and moves no preset more than 8%. The start is 5:23, 30
    /// minutes before that day's sunset, as warmBeforeSunset rounds it. Used as
    /// is when the sun's times aren't known.
    static let fittedSchedule = WarmSchedule(from: 17 * 60 + 23, full: 24 * 60, off: 6 * 60 + 30)
    /// The fitted times against Chicago's sun on the day they were fitted
    /// (2026-10-26, sunset 5:53 PM, sunrise 7:16 AM): warming starts 40
    /// minutes before sunset and ends 46 minutes before sunrise. Full stays at
    /// midnight, a bedtime, which the sun doesn't move. The 40 was only where
    /// those presets happened to sit, so it's rounded to 30: 10 minutes moves
    /// Night Shift 2% at most.
    static let warmBeforeSunset = 30.0
    static let offBeforeSunrise = 46.0

    /// The fitted schedule moved with the season: start and end follow the sun,
    /// and full warmth is at your bedtime (minutes after midnight; past
    /// midnight counts as the same night).
    static func warmSchedule(sun: SunTimes?, bedtime: Int = fittedSchedule.full) -> WarmSchedule {
        let base = sun.map { WarmSchedule(from: Int(($0.sunset - warmBeforeSunset).rounded()),
                                          full: fittedSchedule.full,
                                          off: Int(($0.sunrise - offBeforeSunrise).rounded())) } ?? fittedSchedule
        let bed = bedtime % (24 * 60)
        return WarmSchedule(from: base.from, full: bed <= base.from ? bed + 24 * 60 : bed, off: base.off)
    }

    static func nightShift(minuteOfDay m: Int, schedule: WarmSchedule = fittedSchedule) -> Double {
        // Minutes since the ramp began, counting past midnight.
        let since = (m - schedule.from + 24 * 60) % (24 * 60)
        let ramp = schedule.full - schedule.from
        let offAfter = (schedule.off - schedule.from + 24 * 60) % (24 * 60)
        if since <= ramp { return 100 * Double(since) / Double(ramp) }
        if since < offAfter { return 100 }
        return 0
    }

    // MARK: - The sun

    /// Sunrise and sunset in minutes after local midnight.
    struct SunTimes: Equatable {
        var sunrise: Double
        var sunset: Double
    }

    /// Sunrise and sunset on a day at a place, by NOAA's solar formulas (within
    /// a minute or two of their tables). `utcOffset` is the place's offset from
    /// UTC in hours on that day; longitude is east-positive. Nil where the sun
    /// doesn't rise or set that day.
    static func sunTimes(year: Int, month: Int, day: Int, latitude: Double, longitude: Double, utcOffset: Double) -> SunTimes? {
        let rad = Double.pi / 180
        let a = (14 - month) / 12, y = year + 4800 - a, mo = month + 12 * a - 3
        let jdn = day + (153 * mo + 2) / 5 + 365 * y + y / 4 - y / 100 + y / 400 - 32045
        // Local noon, in Julian centuries since 2000.
        let t = (Double(jdn) - utcOffset / 24 - 2_451_545) / 36525
        let l = (280.46646 + t * (36000.76983 + t * 0.0003032)).truncatingRemainder(dividingBy: 360)
        let m = 357.52911 + t * (35999.05029 - 0.0001537 * t)
        let e = 0.016708634 - t * (0.000042037 + 0.0000001267 * t)
        let c = sin(m * rad) * (1.914602 - t * (0.004817 + 0.000014 * t))
            + sin(2 * m * rad) * (0.019993 - 0.000101 * t) + sin(3 * m * rad) * 0.000289
        let omega = (125.04 - 1934.136 * t) * rad
        let lambda = l + c - 0.00569 - 0.00478 * sin(omega)
        let eps = 23 + (26 + (21.448 - t * (46.815 + t * (0.00059 - t * 0.001813))) / 60) / 60 + 0.00256 * cos(omega)
        let decl = asin(sin(eps * rad) * sin(lambda * rad))
        let yv = pow(tan(eps * rad / 2), 2)
        let eqTime = 4 / rad * (yv * sin(2 * l * rad) - 2 * e * sin(m * rad)
            + 4 * e * yv * sin(m * rad) * cos(2 * l * rad)
            - 0.5 * yv * yv * sin(4 * l * rad) - 1.25 * e * e * sin(2 * m * rad))
        let cosHA = cos(90.833 * rad) / (cos(latitude * rad) * cos(decl)) - tan(latitude * rad) * tan(decl)
        guard abs(cosHA) <= 1 else { return nil }
        let ha = acos(cosHA) / rad
        let noon = 720 - 4 * longitude - eqTime + utcOffset * 60
        return SunTimes(sunrise: noon - 4 * ha, sunset: noon + 4 * ha)
    }

    /// Where someone said they are, in whole degrees: all a sunset needs, and no
    /// nearer than that to where they live.
    struct Place: Codable, Equatable {
        var latitude: Int
        var longitude: Int
        /// The time zone it was picked in. Elsewhere it's left behind, so a trip
        /// still moves the sun with the clock.
        var zone: String
        /// What it was searched for as. A click on the map has none.
        var name: String?

        /// Rounded here, so a search keeps no more of a place than a click does.
        init(near latitude: Double, _ longitude: Double, zone: String, name: String? = nil) {
            self.latitude = Int(latitude.rounded())
            self.longitude = Int(longitude.rounded())
            self.zone = zone
            self.name = name
        }
    }

    /// A place from the time zone table (`zone.tab`): "+415100-0873900" is
    /// 41°51'00" N, 87°39'00" W. Nil when it doesn't parse.
    static func coordinates(iso6709 text: String) -> (latitude: Double, longitude: Double)? {
        let chars = Array(text)
        guard let split = chars.indices.dropFirst().first(where: { chars[$0] == "+" || chars[$0] == "-" }) else { return nil }
        func parse(_ part: ArraySlice<Character>, degreeDigits: Int) -> Double? {
            guard let sign = part.first, sign == "+" || sign == "-" else { return nil }
            let digits = Array(part.dropFirst())
            guard digits.count >= degreeDigits + 2, digits.allSatisfy(\.isNumber) else { return nil }
            let d = Double(String(digits[0..<degreeDigits]))!
            let mi = Double(String(digits[degreeDigits..<degreeDigits + 2]))!
            let se = digits.count >= degreeDigits + 4 ? Double(String(digits[degreeDigits + 2..<degreeDigits + 4]))! : 0
            return (sign == "-" ? -1 : 1) * (d + mi / 60 + se / 3600)
        }
        guard let lat = parse(chars[..<split], degreeDigits: 2),
              let lon = parse(chars[split...], degreeDigits: 3) else { return nil }
        return (lat, lon)
    }

    // MARK: - The room

    /// Where the room sits on the popup's meter, 0 to 1, from 0.1 lux to 1000
    /// on a log scale, so the dark steps the sensor can tell apart show. For
    /// showing only; brightness uses `factor`.
    static func meterPosition(lux: Double) -> Double {
        let lo = log10(0.1), hi = log10(1000.0)
        return min(max((log10(max(lux, 0.1)) - lo) / (hi - lo), 0), 1)
    }

    /// Averages the sensor so the monitor follows the room, not the reading.
    /// A median of the last 5 seconds first drops a hand passing the notch
    /// (30 → 600 lux and back within a second); a short average then smooths
    /// what's left, so shutting the blinds (237 → 35 lux in eight seconds) or a
    /// cloud lands in about 20 seconds. Big changes are meant to be seen; most
    /// are small. Works on log lux, so a halving of the light moves it the same
    /// at any level.
    struct Smoother {
        /// Seconds for the average to cover ~63% of a step change.
        var timeConstant: Double = 6
        /// Readings the median is taken over, one a second.
        var medianWindow = 5
        private(set) var logLux: Double?
        private var recent: [Double] = []

        init(timeConstant: Double = 6, medianWindow: Int = 5) {
            self.timeConstant = timeConstant
            self.medianWindow = medianWindow
        }

        var lux: Double? { logLux.map { exp($0) - 1 } }

        /// Feed one reading taken `dt` seconds after the last. The first reading
        /// is taken as is, so Auto starts from the room it finds.
        mutating func add(lux: Double, dt: Double) -> Double {
            recent.append(max(lux, 0))
            if recent.count > medianWindow { recent.removeFirst() }
            let median = recent.sorted()[recent.count / 2]
            let x = log(median + 1)
            if let current = logLux {
                let alpha = 1 - exp(-dt / timeConstant)
                logLux = current + alpha * (x - current)
            } else {
                logLux = x
            }
            return exp(logLux!) - 1
        }
    }

    /// Moves `value` toward `target` by at most `maxStep`. The monitor eases to
    /// a new target instead of jumping, whatever moved the target.
    static func step(_ value: Double, toward target: Double, maxStep: Double) -> Double {
        let d = target - value
        return abs(d) <= maxStep ? target : value + (d > 0 ? maxStep : -maxStep)
    }

    private static func clamp(_ v: Double) -> Double { min(max(v, 0), 100) }
}
