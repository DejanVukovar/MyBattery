import Foundation

/// Statistics for one day (key "yyyy-MM-dd").
struct DayStats: Codable {
    var batterySeconds: Double = 0   // on battery, awake + asleep
    var sleepSeconds: Double = 0     // part of batterySeconds spent asleep
    var chargingSeconds: Double = 0  // plugged in and charging
    var fullSeconds: Double = 0      // plugged in, not charging
    var drainedPercent: Double = 0
    var chargedPercent: Double = 0
    var chargeCount: Int = 0
    var sleepDrainedPercent: Double = 0 // part of drainedPercent lost while asleep
    var lowPowerSeconds: Double = 0     // awake on battery with Low Power Mode on
    var lowPowerDrained: Double = 0     // % drained awake with Low Power Mode on
    var highPluggedSeconds: Double = 0  // plugged in at ≥ 95 %
    var hotChargeSeconds: Double = 0    // plugged in at ≥ 35 °C
    var wattSeconds: Double = 0         // energy used on battery while awake, in joules (W·s)
    var wattTime: Double = 0            // seconds covered by wattSeconds
    // Daily battery snapshot (last value seen that day)
    var cycleCount: Int?
    var maxCapacity: Int?
    var designCapacity: Int?

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        batterySeconds = try c.decodeIfPresent(Double.self, forKey: .batterySeconds) ?? 0
        sleepSeconds = try c.decodeIfPresent(Double.self, forKey: .sleepSeconds) ?? 0
        chargingSeconds = try c.decodeIfPresent(Double.self, forKey: .chargingSeconds) ?? 0
        fullSeconds = try c.decodeIfPresent(Double.self, forKey: .fullSeconds) ?? 0
        drainedPercent = try c.decodeIfPresent(Double.self, forKey: .drainedPercent) ?? 0
        chargedPercent = try c.decodeIfPresent(Double.self, forKey: .chargedPercent) ?? 0
        chargeCount = try c.decodeIfPresent(Int.self, forKey: .chargeCount) ?? 0
        sleepDrainedPercent = try c.decodeIfPresent(Double.self, forKey: .sleepDrainedPercent) ?? 0
        lowPowerSeconds = try c.decodeIfPresent(Double.self, forKey: .lowPowerSeconds) ?? 0
        lowPowerDrained = try c.decodeIfPresent(Double.self, forKey: .lowPowerDrained) ?? 0
        highPluggedSeconds = try c.decodeIfPresent(Double.self, forKey: .highPluggedSeconds) ?? 0
        hotChargeSeconds = try c.decodeIfPresent(Double.self, forKey: .hotChargeSeconds) ?? 0
        wattSeconds = try c.decodeIfPresent(Double.self, forKey: .wattSeconds) ?? 0
        wattTime = try c.decodeIfPresent(Double.self, forKey: .wattTime) ?? 0
        cycleCount = try c.decodeIfPresent(Int.self, forKey: .cycleCount)
        maxCapacity = try c.decodeIfPresent(Int.self, forKey: .maxCapacity)
        designCapacity = try c.decodeIfPresent(Int.self, forKey: .designCapacity)
    }
}

/// One stretch on battery: from unplugging until plugging back in.
struct Session: Codable, Identifiable {
    var id = UUID()
    var start: Date
    var end: Date
    var startPercent: Int
    var endPercent: Int
    var drainedPercent: Double = 0
    var isOpen: Bool = true
    var sleepSeconds: Double = 0   // part of the session spent asleep
    var energyJ: Double = 0        // energy measured while awake (W·s)
    var energyTime: Double = 0     // awake seconds covered by energyJ
    var pausedSeconds: Double = 0  // time the Mac was off or the app wasn't running (not counted)
    var appJ: [String: Double] = [:]   // energy per app during this session (W·s)
    var lowPowerSeconds: Double = 0    // awake time with Low Power Mode on
    var lowPowerDrained: Double = 0    // % drained awake with Low Power Mode on

    init(start: Date, end: Date, startPercent: Int, endPercent: Int) {
        self.start = start; self.end = end; self.startPercent = startPercent; self.endPercent = endPercent
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        start = try c.decode(Date.self, forKey: .start)
        end = try c.decode(Date.self, forKey: .end)
        startPercent = try c.decode(Int.self, forKey: .startPercent)
        endPercent = try c.decode(Int.self, forKey: .endPercent)
        drainedPercent = try c.decodeIfPresent(Double.self, forKey: .drainedPercent) ?? 0
        isOpen = try c.decodeIfPresent(Bool.self, forKey: .isOpen) ?? false
        sleepSeconds = try c.decodeIfPresent(Double.self, forKey: .sleepSeconds) ?? 0
        energyJ = try c.decodeIfPresent(Double.self, forKey: .energyJ) ?? 0
        energyTime = try c.decodeIfPresent(Double.self, forKey: .energyTime) ?? 0
        pausedSeconds = try c.decodeIfPresent(Double.self, forKey: .pausedSeconds) ?? 0
        appJ = try c.decodeIfPresent([String: Double].self, forKey: .appJ) ?? [:]
        lowPowerSeconds = try c.decodeIfPresent(Double.self, forKey: .lowPowerSeconds) ?? 0
        lowPowerDrained = try c.decodeIfPresent(Double.self, forKey: .lowPowerDrained) ?? 0
    }

    /// Time on battery, without the time the Mac was shut down.
    /// Wall-clock time from unplugging to plugging in.
    var totalSeconds: Double { max(0, end.timeIntervalSince(start)) }
    /// Time asleep or shut down (or the app not running) during the session.
    var offSeconds: Double { sleepSeconds + pausedSeconds }
    /// Time the Mac was awake on battery: the main number for a session.
    var awakeSeconds: Double { max(0, totalSeconds - offSeconds) }
    var duration: Double { awakeSeconds }
    /// Live awake time at `now` for a session in progress.
    func elapsed(at now: Date) -> Double { max(0, now.timeIntervalSince(start) - offSeconds) }
    /// Live total (wall-clock) time at `now`.
    func total(at now: Date) -> Double { max(0, now.timeIntervalSince(start)) }
    var usedPercent: Double { max(drainedPercent, Double(startPercent - endPercent)) }
    var averageWatts: Double? { energyTime >= 60 ? energyJ / energyTime : nil }
    /// % per awake hour.
    var percentPerHour: Double? {
        guard awakeSeconds >= 600, usedPercent >= 2 else { return nil }
        return usedPercent / (awakeSeconds / 3600)
    }
}

/// A battery level sample for the charts.
struct Sample: Codable {
    var t: Date
    var percent: Int
    var watts: Double
}

struct SleepEvent: Codable, Identifiable {
    var id = UUID()
    var sleep: Date
    var wake: Date
    var onBattery: Bool
    var drained: Int
}

/// Everything the app keeps on disk.
struct Store: Codable {
    var days: [String: DayStats] = [:]
    var sessions: [Session] = []
    var samples: [Sample] = []
    var sleeps: [SleepEvent] = []
    /// Per-app energy on battery: day key → app name → usage. Kept for 365 days.
    var appEnergy: [String: [String: AppDayUsage]] = [:]
    /// App name → .app bundle path (for icons).
    var appPaths: [String: String] = [:]
    /// Total % drained on battery since first launch. 100% = 1 discharge cycle.
    var totalDrainedPercent: Double = 0
    var chargeCount: Int = 0
    /// Total % charged since first launch.
    var totalChargedPercent: Double = 0
    var firstLaunch: Date = Date()

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        days = try c.decodeIfPresent([String: DayStats].self, forKey: .days) ?? [:]
        sessions = try c.decodeIfPresent([Session].self, forKey: .sessions) ?? []
        samples = try c.decodeIfPresent([Sample].self, forKey: .samples) ?? []
        sleeps = try c.decodeIfPresent([SleepEvent].self, forKey: .sleeps) ?? []
        appEnergy = try c.decodeIfPresent([String: [String: AppDayUsage]].self, forKey: .appEnergy) ?? [:]
        appPaths = try c.decodeIfPresent([String: String].self, forKey: .appPaths) ?? [:]
        totalDrainedPercent = try c.decodeIfPresent(Double.self, forKey: .totalDrainedPercent) ?? 0
        chargeCount = try c.decodeIfPresent(Int.self, forKey: .chargeCount) ?? 0
        totalChargedPercent = try c.decodeIfPresent(Double.self, forKey: .totalChargedPercent) ?? 0
        firstLaunch = try c.decodeIfPresent(Date.self, forKey: .firstLaunch) ?? Date()
    }
}

enum DayKey {
    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar.current
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone.current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func of(_ date: Date) -> String { formatter.string(from: date) }
    static func date(_ key: String) -> Date? { formatter.date(from: key) }
}

enum Fmt {
    /// 8130 seconds -> "2h 15m"
    static func duration(_ seconds: Double) -> String {
        let total = max(0, Int(seconds / 60))
        let d = total / 1440, h = (total % 1440) / 60, m = total % 60
        if d > 0 { return "\(d)d \(h)h" }
        if h == 0 { return "\(m)m" }
        return "\(h)h \(m)m"
    }

    /// 135 minutes -> "2:15"
    static func percent(_ v: Double, digits: Int = 0) -> String { number(v, digits: digits) + "%" }

    /// Signed percentage change, e.g. "−6%" or "+2%".
    static func change(_ v: Double) -> String {
        let r = Int(v.rounded())
        return r > 0 ? "+\(r)%" : (r < 0 ? "−\(-r)%" : "0%")
    }

    static func month(_ d: Date) -> String { date(d, "MMMy") }

    static func clock(minutes: Int) -> String {
        String(format: "%d:%02d", minutes / 60, minutes % 60)
    }

    static func date(_ d: Date, _ template: String) -> String {
        let f = DateFormatter()
        f.locale = L10n.current.locale
        f.setLocalizedDateFormatFromTemplate(template)
        return f.string(from: d)
    }

    static func day(_ d: Date) -> String { date(d, "dMMM") }
    static func time(_ d: Date) -> String { date(d, "HHmm") }
    static func fullDate(_ d: Date) -> String { date(d, "yMMMd") }

    static func number(_ v: Double, digits: Int) -> String {
        let f = NumberFormatter()
        f.locale = L10n.current.locale
        f.minimumFractionDigits = digits
        f.maximumFractionDigits = digits
        return f.string(from: NSNumber(value: v)) ?? String(format: "%.\(digits)f", v)
    }

    static func temperature(_ celsius: Double) -> String {
        if UserDefaults.standard.string(forKey: Settings.tempUnit) == "f" {
            return number(celsius * 9 / 5 + 32, digits: 1) + " °F"
        }
        return number(celsius, digits: 1) + " °C"
    }

    static func bytes(_ b: UInt64) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(b), countStyle: .memory)
    }
}

/// What the menu bar item shows: any combination, in this fixed order. Text items are joined with " · ".
/// Stored as a comma list under "menuBarItems"; replaces the single "menuBarStyle" choice (3.5.1).
enum MenuBarItems {
    static let key = "menuBarItems"
    static let order = ["symbol", "percent", "remaining", "today", "since", "watts"]

    static func parse(_ s: String) -> Set<String> { Set(s.split(separator: ",").map(String.init)) }
    static func join(_ items: Set<String>) -> String { order.filter(items.contains).joined(separator: ",") }

    /// The old single style mapped to the same look.
    static func fromStyle(_ style: String) -> [String] {
        switch style {
        case "symbol": return ["symbol"]
        case "percent": return ["percent"]
        case "symbolPercent": return ["symbol", "percent"]
        case "remaining": return ["symbol", "remaining"]
        case "since": return ["symbol", "since"]
        case "today": return ["symbol", "today"]
        case "percentRemaining": return ["symbol", "percent", "remaining"]
        case "percentSince": return ["symbol", "percent", "since"]
        case "watts": return ["watts"]
        case "percentWatts": return ["percent", "watts"]
        case "symbolWatts": return ["symbol", "watts"]
        default: return ["symbol", "percent", "today"]   // "percentToday", the old default
        }
    }

    /// First launch with 3.5.1: keep the look the user had.
    static func migrate() {
        let d = UserDefaults.standard
        guard d.string(forKey: key) == nil else { return }
        d.set(fromStyle(d.string(forKey: Settings.menuBarStyle) ?? "percentToday").joined(separator: ","), forKey: key)
    }
}

/// UserDefaults keys and defaults.
enum Settings {
    static let language = "language"
    static let menuBarStyle = "menuBarStyle"
    static let tempUnit = "tempUnit"
    static let notifyFull = "notifyFull"
    static let notify80 = "notify80"
    static let notify40 = "notify40"
    static let notify20 = "notify20"
    static let notify10 = "notify10"
    static let notifyWeekly = "notifyWeekly"
    static let lastWeeklyReport = "lastWeeklyReport"
    static let notifyHot = "notifyHot"
    static let hotLimit = "hotLimit"
    static let notifyCalibration = "notifyCalibration"
    static let lastCalibrationReminder = "lastCalibrationReminder"
    static let miniWindow = "miniWindow"
    static let notifySleepDrain = "notifySleepDrain"
    static let sleepDrainLimit = "sleepDrainLimit"
    static let autoLowPower = "autoLowPower"
    static let autoLowPowerBelow = "autoLowPowerBelow"
    static let autoLowPowerActive = "autoLowPowerActive"
    static let hotkeyOpen = "hotkeyOpen"
    static let hotkeyOpenKey = "hotkeyOpenKey"
    static let hotkeyLowPower = "hotkeyLowPower"
    static let hotkeyLowPowerKey = "hotkeyLowPowerKey"
    static let pdfAuto = "pdfAuto"
    static let lastPdfMonth = "lastPdfMonth"
    static let autoCheckUpdates = "autoCheckUpdates"
    static let autoInstallUpdates = "autoInstallUpdates"
    static let lastUpdateCheck = "lastUpdateCheck"
    static let notifyAppHog = "notifyAppHog"
    static let hogWatts = "hogWatts"
    static let hogPercent = "hogPercent"
    static let hogIgnored = "hogIgnored"

    static var hotLimitCelsius: Double { UserDefaults.standard.object(forKey: hotLimit) as? Double ?? 40 }

    static func bool(_ key: String, default value: Bool) -> Bool {
        UserDefaults.standard.object(forKey: key) as? Bool ?? value
    }
}

/// Real-use runtime estimate: awake time on battery vs. % drained while awake (sleep excluded).
struct RuntimeEstimate {
    var awakeSeconds: Double = 0
    var drained: Double = 0

    static let minimumDrain: Double = 20

    init() {}
    init<S: Sequence>(_ days: S) where S.Element == DayStats {
        for s in days {
            awakeSeconds += max(0, s.batterySeconds - s.sleepSeconds)
            drained += max(0, s.drainedPercent - s.sleepDrainedPercent)
        }
    }

    var isReliable: Bool { drained >= Self.minimumDrain && awakeSeconds > 0 }
    /// How long 100% lasts, in seconds.
    var fullChargeSeconds: Double? { isReliable ? awakeSeconds / drained * 100 : nil }
    /// Average drain in % per hour of awake use.
    var percentPerHour: Double? { isReliable ? drained / (awakeSeconds / 3600) : nil }
}

/// What Low Power Mode saved in a period, compared with the normal (Low Power off) drain rate.
struct LowPowerSavings {
    var lowPowerSeconds: Double = 0
    var lowPowerDrained: Double = 0
    /// Normal awake drain with Low Power off, in % per hour (nil = not enough data yet).
    var baselineRate: Double?

    init<S: Sequence>(_ days: S, baselineRate: Double?) where S.Element == DayStats {
        for d in days { lowPowerSeconds += d.lowPowerSeconds; lowPowerDrained += d.lowPowerDrained }
        self.baselineRate = baselineRate
    }

    var hasData: Bool { baselineRate != nil && lowPowerSeconds >= 60 }
    /// % of battery saved.
    var savedPercent: Double {
        guard let b = baselineRate else { return 0 }
        return max(0, lowPowerSeconds / 3600 * b - lowPowerDrained)
    }
    /// Extra battery time gained, in seconds (saved energy at the normal pace).
    var extraSeconds: Double {
        guard let b = baselineRate, b > 0 else { return 0 }
        return savedPercent / b * 3600
    }
    /// How much less Low Power used, in % (nil until there is enough Low Power drain to compare).
    var reduction: Double? {
        guard let b = baselineRate, b > 0, lowPowerSeconds >= 1800, lowPowerDrained >= 3 else { return nil }
        return max(0, (1 - (lowPowerDrained / (lowPowerSeconds / 3600)) / b) * 100)
    }
}

/// One app's energy use on battery during one day.
struct AppDayUsage: Codable {
    var j: Double = 0   // joules
    var s: Double = 0   // seconds the app was active (drawing ≥ 0.05 W) on battery
}

/// One app's total over a period.
struct AppTotal: Identifiable {
    var id: String { name }
    let name: String
    let joules: Double
    let seconds: Double
    var wh: Double { joules / 3600 }
}
