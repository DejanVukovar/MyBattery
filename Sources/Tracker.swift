import AppKit
import Foundation
import IOKit.ps
import UserNotifications

/// Watches the battery, records time per power state per day, sessions, samples,
/// sleep, charges and discharge cycles. Everything runs on the main thread.
final class Tracker: ObservableObject {
    @Published private(set) var store: Store
    @Published private(set) var details: BatteryDetails?
    let energy = EnergyMonitor()
    /// Low Power Mode currently in effect (follows the active power source).
    @Published private(set) var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    @Published var lowPowerError: String?
    /// Shows the detail view of the battery session in progress (or the last one).
    @Published var showSessionDetail = false
    /// Session picked in a list for the detail view (nil = the current or last one).
    @Published var detailSessionID: UUID?

    func openSessionDetail(_ s: Session) {
        detailSessionID = s.id
        showSessionDetail = true
    }
    /// Low Power setting per power source, read in the background (nil = not reported).
    @Published private(set) var modeSettings: (battery: Bool?, adapter: Bool?) = (nil, nil)
    @Published private(set) var modeBusy = false
    /// Low Power state the user just asked for, shown until macOS confirms it.
    /// (launchd starts the helper at most about every 10 s, so a change can take a few seconds.)
    @Published private(set) var pendingLowPower: Bool?
    private var pendingToken = 0
    private let modeQueue = DispatchQueue(label: "mybattery.powermode")
    private var hotWarned = false
    private var lastLowPowerFlag = ProcessInfo.processInfo.isLowPowerModeEnabled
    private var justWoke = false

    private var lastTick = Date()
    private var lastSave = Date.distantPast
    private var lastState: PowerState = .none
    private var lastPercent: Int?
    private var sleepStart: Date?
    private var sleepState: PowerState = .none
    private var sleepPercent: Int?
    private var timer: Timer?
    private var runLoopSource: CFRunLoopSource?
    private let fileURL: URL

    init(dataDirectory: URL = Migration.dataDirectory) {
        L10n.migrateLanguage()
        let dir = dataDirectory
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        fileURL = dir.appendingPathComponent("data.json")

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let data = try? Data(contentsOf: fileURL),
           let saved = try? decoder.decode(Store.self, from: data) {
            store = saved
        } else {
            store = Store()
        }

        // 3.6b: power blips of a few seconds were saved as battery sessions ("0m, 39% → 39%"). Drop them once.
        if !UserDefaults.standard.bool(forKey: "blipSessionsCleaned") {
            // Each blip also counted as a new charge when the power came back.
            for b in store.sessions where !b.isOpen && Self.isBlip(b) {
                let key = DayKey.of(b.end)
                if let c = store.days[key]?.chargeCount, c > 1 {
                    store.days[key]?.chargeCount = c - 1
                    store.chargeCount = max(0, store.chargeCount - 1)
                }
            }
            store.sessions.removeAll { !$0.isOpen && Self.isBlip($0) }
            UserDefaults.standard.set(true, forKey: "blipSessionsCleaned")
        }

        // A session left open when the app last quit is closed at its last known time.
        let now = Date()
        let d = BatteryReader.read()
        details = d
        lastTick = now
        lastState = d?.state ?? .none
        lastPercent = d?.percent

        // A battery session only ends when the charger is connected. After a shutdown, restart or app
        // relaunch on battery, the session continues; the time in between is paused (not counted).
        // If the level is clearly higher than when we last saw it, it was charged meanwhile: start anew.
        let resume = store.sessions.lastIndex(where: { $0.isOpen })
        for i in store.sessions.indices where store.sessions[i].isOpen && i != resume {
            store.sessions[i].isOpen = false
        }
        if let i = resume {
            let s = store.sessions[i]
            if lastState == .battery, let p = d?.percent, p <= s.endPercent + 2 {
                store.sessions[i].pausedSeconds += max(0, now.timeIntervalSince(s.end))
                store.sessions[i].end = now
                store.sessions[i].endPercent = p
            } else {
                store.sessions[i].isOpen = false
            }
        }
        if lastState == .battery, let p = d?.percent, !store.sessions.contains(where: { $0.isOpen }) {
            startSession(at: now, percent: p)
        }
        if let d { snapshot(d, at: now); addSample(d, at: now) }

        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        startObserving()
        save()
        energy.reset(at: store.sessions.last(where: { $0.isOpen })?.start ?? now)
        energy.sample(onBattery: lastState == .battery, at: now)
        DispatchQueue.main.async { MiniWindow.shared.attach(self) }
        HotKeys.shared.onLowPower = { [weak self] in self?.toggleLowPower() }
        HogAlert.shared.setUp()
        DispatchQueue.main.async { HotKeys.shared.register() }
        modeQueue.async { _ = PowerMode.isSupported }
        refreshLowPower()
        NotificationCenter.default.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil,
                                               queue: .main) { [weak self] _ in self?.refreshLowPower() }
    }

    // MARK: - Values for the UI

    func stats(for date: Date) -> DayStats { store.days[DayKey.of(date)] ?? DayStats() }
    var today: DayStats { stats(for: Date()) }

    /// Discharge cycles: every 100% drained on battery = 1 cycle.
    var dischargeCycles: Double { store.totalDrainedPercent / 100 }

    var recentSessions: [Session] { Array(store.sessions.suffix(10).reversed()) }
    var recentSleeps: [SleepEvent] { Array(store.sleeps.suffix(10).reversed()) }

    /// Days in chronological order.
    var dayList: [(date: Date, stats: DayStats)] {
        store.days.keys.sorted().compactMap { key in
            guard let date = DayKey.date(key), let s = store.days[key] else { return nil }
            return (date, s)
        }
    }

    func total(lastDays n: Int, _ kp: KeyPath<DayStats, Double>) -> Double {
        let cal = Calendar.current
        let start = cal.startOfDay(for: Date())
        return (0..<n).reduce(0) { sum, offset in
            let day = cal.date(byAdding: .day, value: -offset, to: start) ?? start
            return sum + stats(for: day)[keyPath: kp]
        }
    }

    var totalBatterySeconds: Double { store.days.values.reduce(0) { $0 + $1.batterySeconds } }

    var avgBatteryTime30: Double? {
        let cutoff = Calendar.current.date(byAdding: .day, value: -30, to: Date()) ?? Date()
        let recent = dayList.filter { $0.date >= cutoff }
        guard !recent.isEmpty else { return nil }
        return recent.reduce(0) { $0 + $1.stats.batterySeconds } / Double(recent.count)
    }

    private var capacitySnapshots: [(date: Date, value: Int)] {
        dayList.compactMap { e in e.stats.maxCapacity.map { (e.date, $0) } }
    }

    var cycleSnapshots: [(date: Date, value: Int)] {
        dayList.compactMap { e in e.stats.cycleCount.map { (e.date, $0) } }
    }

    var capacityHistory: [(date: Date, value: Int)] { capacitySnapshots }

    // MARK: - Low Power savings

    /// Normal awake drain (Low Power off) over the last 30 days, % per hour. Needs ≥ 2 h and ≥ 3 %.
    var normalDrainRate: Double? {
        let cutoff = Calendar.current.date(byAdding: .day, value: -30, to: Calendar.current.startOfDay(for: Date())) ?? Date()
        var secs = 0.0, drain = 0.0
        for e in dayList where e.date >= cutoff {
            let s = e.stats
            secs += max(0, s.batterySeconds - s.sleepSeconds - s.lowPowerSeconds)
            drain += max(0, s.drainedPercent - s.sleepDrainedPercent - s.lowPowerDrained)
        }
        guard secs >= 7200, drain >= 3 else { return nil }
        return drain / (secs / 3600)
    }

    func lowPowerSavings(since start: Date?) -> LowPowerSavings {
        let days = dayList.filter { start == nil || $0.date >= start! }.map(\.stats)
        return LowPowerSavings(days, baselineRate: normalDrainRate)
    }

    var lowPowerToday: LowPowerSavings { lowPowerSavings(since: Calendar.current.startOfDay(for: Date())) }
    var lowPowerMonth: LowPowerSavings { lowPowerSavings(since: Calendar.current.dateInterval(of: .month, for: Date())?.start) }
    var lowPowerYear: LowPowerSavings { lowPowerSavings(since: Calendar.current.dateInterval(of: .year, for: Date())?.start) }
    var lowPowerAllTime: LowPowerSavings { lowPowerSavings(since: nil) }

    /// Extra hours gained per calendar month (for the chart).
    var lowPowerByMonth: [(month: Date, hours: Double)] {
        let cal = Calendar.current
        let base = normalDrainRate
        let groups = Dictionary(grouping: dayList) { cal.dateInterval(of: .month, for: $0.date)?.start ?? $0.date }
        return groups.keys.sorted().compactMap { m in
            let s = LowPowerSavings(groups[m]!.map(\.stats), baselineRate: base)
            return s.lowPowerSeconds > 0 ? (m, s.extraSeconds / 3600) : nil
        }
    }

    /// Battery energy in Wh for a given % (uses the current full charge capacity and voltage).
    func wattHours(percent: Double) -> Double? {
        guard let cap = details?.maxCapacity, let v = details?.voltage else { return nil }
        return Double(cap) / 1000 * v * percent / 100
    }

    struct CycleEstimate {
        let perDay: Double      // cycles gained per day
        let target: Int         // rated cycle count
        let current: Int
        var daysLeft: Double { Double(max(0, target - current)) / perDay }
        var date: Date { Date().addingTimeInterval(daysLeft * 86400) }
    }

    /// When the rated cycle count (usually 1000) will be reached at the current pace.
    /// Needs at least 7 days of daily snapshots and at least one cycle gained in that time.
    var cycleEstimate: CycleEstimate? {
        let s = cycleSnapshots
        guard let first = s.first, let last = s.last else { return nil }
        // Days with data, counted inclusively: 28 Nov … 4 Dec is 7 days (snapshot dates are midnights).
        let days = last.date.timeIntervalSince(first.date) / 86400 + 1
        let gained = last.value - first.value
        guard days >= 7, gained >= 1 else { return nil }
        return CycleEstimate(perDay: Double(gained) / days, target: details?.designCycleCount ?? 1000,
                             current: details?.cycleCount ?? last.value)
    }

    /// Short text for the estimate: "in ~4.2 years (≈ Mar 2031)".
    var cycleEstimateText: String? {
        guard let e = cycleEstimate else { return nil }
        if e.current >= e.target { return L("cycles_reached") }
        return L("eta_value", L("years", Fmt.number(e.daysLeft / 365, digits: 1)), Fmt.month(e.date))
    }

    var avgDaysPerCycle: Double? {
        let s = cycleSnapshots
        guard let first = s.first, let last = s.last, last.value > first.value else { return nil }
        let days = last.date.timeIntervalSince(first.date) / 86400 + 1
        return days / Double(last.value - first.value)
    }

    var minCapacity: Int? { capacitySnapshots.map(\.value).min() }
    var maxCapacity: Int? { capacitySnapshots.map(\.value).max() }

    var capacityLossPerDay: Double? {
        let s = capacitySnapshots
        guard let first = s.first, let last = s.last else { return nil }
        let days = last.date.timeIntervalSince(first.date) / 86400
        guard days >= 1 else { return nil }
        return Double(first.value - last.value) / days
    }

    var avgDischargeCyclesPerDay: Double {
        let days = max(1, Date().timeIntervalSince(store.firstLaunch) / 86400)
        return dischargeCycles / days
    }

    // MARK: - Runtime report

    func runtime(lastDays n: Int) -> RuntimeEstimate {
        let cal = Calendar.current
        let start = cal.date(byAdding: .day, value: -(n - 1), to: cal.startOfDay(for: Date())) ?? Date()
        return RuntimeEstimate(dayList.filter { $0.date >= start }.map(\.stats))
    }

    var runtimeAllTime: RuntimeEstimate { RuntimeEstimate(store.days.values) }

    /// One estimate per calendar month that has enough data, oldest first.
    var monthlyRuntime: [(month: Date, estimate: RuntimeEstimate)] {
        let cal = Calendar.current
        let groups = Dictionary(grouping: dayList) { cal.dateInterval(of: .month, for: $0.date)?.start ?? $0.date }
        return groups.keys.sorted().compactMap { m in
            let e = RuntimeEstimate(groups[m]!.map(\.stats))
            return e.isReliable ? (m, e) : nil
        }
    }

    /// Change of the last-7-days runtime vs. the previous calendar month, in %.
    var runtimeChangeVsPreviousMonth: Double? {
        let cal = Calendar.current
        guard let now7 = runtime(lastDays: 7).fullChargeSeconds,
              let thisMonth = cal.dateInterval(of: .month, for: Date())?.start,
              let prev = cal.date(byAdding: .month, value: -1, to: thisMonth),
              let base = monthlyRuntime.first(where: { $0.month == prev })?.estimate.fullChargeSeconds
        else { return nil }
        return (now7 / base - 1) * 100
    }

    // MARK: - Observing

    private func startObserving() {
        let context = Unmanaged.passUnretained(self).toOpaque()
        if let src = IOPSNotificationCreateRunLoopSource({ ctx in
            guard let ctx else { return }
            Unmanaged<Tracker>.fromOpaque(ctx).takeUnretainedValue().tick()
        }, context)?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), src, .defaultMode)
            runLoopSource = src
        }

        let t = Timer(timeInterval: 30, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        Task { @MainActor in Updater.shared.start() }

        let nc = NSWorkspace.shared.notificationCenter
        nc.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            self?.willSleep()
        }
        nc.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.didWake()
        }
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            self?.tick()
            self?.save()
        }
    }

    func tick() {
        if sleepStart != nil { powerChangedWhileSleeping(); return } // sleep time is handled on wake
        let now = Date()
        let d = BatteryReader.read()
        let state = d?.state ?? .none
        let p = d?.percent
        var changed = false

        addTime(state: lastState, from: lastTick, to: now, asleep: false, lowPower: lastLowPowerFlag)
        recordExtras(from: lastTick, to: now)

        if let old = lastPercent, let p {
            if lastState == .battery && p < old {
                addDrain(Double(old - p), at: now)
                if lastLowPowerFlag && !justWoke {
                    store.days[DayKey.of(now), default: DayStats()].lowPowerDrained += Double(old - p)
                    if let i = store.sessions.lastIndex(where: { $0.isOpen }) {
                        store.sessions[i].lowPowerDrained += Double(old - p)
                    }
                }
            }
            if lastState != .battery && lastState != .none && p > old { addCharge(Double(p - old), at: now) }
            if p != old { changed = true }
            notifyIfNeeded(old: old, new: p, state: state)
        }

        if state != lastState {
            changed = true
            var blip = false
            if state == .battery, let p {
                startSession(at: now, percent: p)
            } else if lastState == .battery {
                blip = closeSession(at: now, percent: p ?? lastPercent ?? 0)
            }
            // A power blip of a few seconds (loose cable, the charge helper's adapter pulse) is no new charge.
            if state == .charging && lastState != .charging && !blip { countCharge(at: now) }
        } else if state == .battery, let p {
            updateOpenSession(at: now, percent: p)
        }

        if let d {
            snapshot(d, at: now)
            if addSample(d, at: now) { changed = true }
        }

        weeklyReportIfDue(now: now)
        refreshLowPower()
        calibrationReminderIfDue(now: now)
        autoLowPower(state: state, percent: p)
        monthlyPDFIfDue()
        if let t = d?.temperature { checkHeat(t) }
        if state == .battery && lastState != .battery { energy.reset(at: now) }
        let used = energy.sample(onBattery: state == .battery, at: now)
        if used.seconds > 0 && !used.joules.isEmpty {
            addAppEnergy(used, at: now)
            HogAlert.shared.add(used, paths: energy.bundlePaths, fullWh: fullChargeWh) { [weak self] title, body, info in
                self?.notify(title: title, body: body, category: HogAlert.category, info: info)
            }
        }

        lastTick = now
        lastState = state
        lastPercent = p ?? lastPercent
        justWoke = false
        lastLowPowerFlag = ProcessInfo.processInfo.isLowPowerModeEnabled
        details = d
        if changed || now.timeIntervalSince(lastSave) > 120 { save() }
    }

    /// The charger can be unplugged (or plugged in) in the seconds between "going to sleep" and the actual
    /// sleep, e.g. lid closed, then the cable pulled. The session must start (or end) then, not at wake.
    private func powerChangedWhileSleeping() {
        guard let start = sleepStart, let d = BatteryReader.read() else { return }
        let p = d.percent
        let now = Date()
        if sleepState != .battery, d.state == .battery {
            if !store.sessions.contains(where: { $0.isOpen }) { startSession(at: now, percent: p) }
        } else if sleepState == .battery, d.state != .battery, d.state != .none {
            addTime(state: .battery, from: start, to: now, asleep: true)
            if let i = store.sessions.lastIndex(where: { $0.isOpen }) {
                store.sessions[i].sleepSeconds += now.timeIntervalSince(start)
            }
            closeSession(at: now, percent: p)
        } else { return }
        sleepStart = now
        sleepState = d.state
        sleepPercent = p
        lastState = d.state
        lastPercent = p
        lastTick = now
        save()
    }

    private func willSleep() {
        tick()
        sleepStart = Date()
        sleepState = lastState
        sleepPercent = lastPercent
        save()
    }

    private func didWake() {
        let now = Date()
        if let start = sleepStart {
            let d = BatteryReader.read()
            // Sleep counts as battery time if the Mac was on battery before and after sleeping.
            if sleepState == .battery && d?.state == .battery {
                addTime(state: .battery, from: start, to: now, asleep: true)
                if let i = store.sessions.lastIndex(where: { $0.isOpen }) {
                    store.sessions[i].sleepSeconds += now.timeIntervalSince(start)
                }
            }
            let drained = max(0, (sleepPercent ?? 0) - (d?.percent ?? sleepPercent ?? 0))
            // Kept separately so the runtime report can leave sleep drain out.
            if sleepState == .battery && drained > 0 {
                store.days[DayKey.of(now), default: DayStats()].sleepDrainedPercent += Double(drained)
            }
            let limit = UserDefaults.standard.object(forKey: Settings.sleepDrainLimit) as? Int ?? 5
            if sleepState == .battery, now.timeIntervalSince(start) >= 1800, drained >= limit,
               Settings.bool(Settings.notifySleepDrain, default: true) {
                notify(title: L("sleep_drain_title", "\(drained)%"),
                       body: L("sleep_drain_body", Fmt.duration(now.timeIntervalSince(start))))
            }
            if now.timeIntervalSince(start) >= 60 {
                store.sleeps.append(SleepEvent(sleep: start, wake: now,
                                               onBattery: sleepState == .battery, drained: drained))
                if store.sleeps.count > 500 { store.sleeps.removeFirst(store.sleeps.count - 500) }
            }
        }
        sleepStart = nil
        lastTick = now
        justWoke = true
        tick()
        save()
    }

    // MARK: - Bookkeeping

    /// Adds time to the bucket for a power state, splitting at midnight.
    private func addTime(state: PowerState, from: Date, to: Date, asleep: Bool, lowPower: Bool = false) {
        guard to > from, state != .none else { return }
        let cal = Calendar.current
        var cursor = from
        while cursor < to {
            let nextMidnight = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: cursor)) ?? to
            let end = min(nextMidnight, to)
            let seconds = end.timeIntervalSince(cursor)
            let key = DayKey.of(cursor)
            var s = store.days[key] ?? DayStats()
            switch state {
            case .battery:
                s.batterySeconds += seconds
                if asleep { s.sleepSeconds += seconds } else if lowPower { s.lowPowerSeconds += seconds }
            case .charging: s.chargingSeconds += seconds
            case .full: s.fullSeconds += seconds
            case .none: break
            }
            store.days[key] = s
            cursor = end
        }
    }

    private func addDrain(_ percent: Double, at date: Date) {
        store.days[DayKey.of(date), default: DayStats()].drainedPercent += percent
        store.totalDrainedPercent += percent
        if let i = store.sessions.lastIndex(where: { $0.isOpen }) {
            store.sessions[i].drainedPercent += percent
        }
    }

    private func addCharge(_ percent: Double, at date: Date) {
        store.days[DayKey.of(date), default: DayStats()].chargedPercent += percent
        store.totalChargedPercent += percent
    }

    private func countCharge(at date: Date) {
        store.days[DayKey.of(date), default: DayStats()].chargeCount += 1
        store.chargeCount += 1
    }

    private func snapshot(_ d: BatteryDetails, at date: Date) {
        let key = DayKey.of(date)
        var s = store.days[key] ?? DayStats()
        if let c = d.cycleCount { s.cycleCount = c }
        if let m = d.maxCapacity { s.maxCapacity = m }
        if let dc = d.designCapacity { s.designCapacity = dc }
        store.days[key] = s
    }

    /// Stores a sample every 2 minutes or when the level changes. Keeps 8 days.
    @discardableResult
    private func addSample(_ d: BatteryDetails, at date: Date) -> Bool {
        if let last = store.samples.last,
           last.percent == d.percent, date.timeIntervalSince(last.t) < 120 { return false }
        store.samples.append(Sample(t: date, percent: d.percent, watts: d.watts ?? 0))
        let cutoff = date.addingTimeInterval(-8 * 86400)
        if let first = store.samples.first, first.t < cutoff {
            store.samples.removeAll { $0.t < cutoff }
        }
        return true
    }

    private func startSession(at date: Date, percent: Int) {
        store.sessions.append(Session(start: date, end: date, startPercent: percent, endPercent: percent))
        if store.sessions.count > 1000 { store.sessions.removeFirst(store.sessions.count - 1000) }
    }

    private func updateOpenSession(at date: Date, percent: Int) {
        guard let i = store.sessions.lastIndex(where: { $0.isOpen }) else {
            startSession(at: date, percent: percent)
            return
        }
        store.sessions[i].end = date
        store.sessions[i].endPercent = percent
    }

    /// Closes the open battery session. Returns true when it was only a power blip (under a minute,
    /// nothing drained, no sleep): such a "session" is dropped from the history.
    @discardableResult
    private func closeSession(at date: Date, percent: Int) -> Bool {
        guard let i = store.sessions.lastIndex(where: { $0.isOpen }) else { return false }
        store.sessions[i].end = date
        store.sessions[i].endPercent = percent
        store.sessions[i].isOpen = false
        if Self.isBlip(store.sessions[i]) {
            store.sessions.remove(at: i)
            return true
        }
        return false
    }

    static func isBlip(_ s: Session) -> Bool {
        s.end.timeIntervalSince(s.start) < 60 && s.endPercent >= s.startPercent && s.sleepSeconds == 0 && s.pausedSeconds == 0
    }

    // MARK: - Notifications

    private func notifyIfNeeded(old: Int, new: Int, state: PowerState) {
        if state == .battery {
            for (level, key, def) in [(40, Settings.notify40, false), (20, Settings.notify20, true), (10, Settings.notify10, true)]
            where old > level && new <= level && Settings.bool(key, default: def) {
                notify(title: L("n_level", "\(new)"), body: L("n_plug"))
            }
        } else {
            if old < 80 && new >= 80 && new < 100 && Settings.bool(Settings.notify80, default: false) {
                notify(title: L("n_level", "\(new)"), body: L("n_unplug"))
            }
            if old < 100 && new >= 100 && Settings.bool(Settings.notifyFull, default: true) {
                notify(title: L("n_full"), body: L("n_unplug"))
            }
        }
    }

    /// Time at high charge / heat while plugged in, and energy used on battery (for habits and average power).
    private func recordExtras(from: Date, to: Date) {
        let dt = to.timeIntervalSince(from)
        guard dt > 0, dt < 600 else { return }
        let key = DayKey.of(to)
        if lastState == .charging || lastState == .full {
            if (lastPercent ?? 0) >= 95 { store.days[key, default: DayStats()].highPluggedSeconds += dt }
            if let t = details?.temperature, t >= 35 { store.days[key, default: DayStats()].hotChargeSeconds += dt }
        } else if lastState == .battery, let w = details?.watts {
            store.days[key, default: DayStats()].wattSeconds += abs(w) * dt
            store.days[key, default: DayStats()].wattTime += dt
            if let i = store.sessions.lastIndex(where: { $0.isOpen }) {
                store.sessions[i].energyJ += abs(w) * dt
                store.sessions[i].energyTime += dt
                if lastLowPowerFlag { store.sessions[i].lowPowerSeconds += dt }
            }
        }
    }

    /// Average power on battery while awake, and Wh used, over the last `n` days.
    func averagePower(lastDays n: Int) -> (watts: Double, wh: Double)? {
        let cal = Calendar.current
        let start = cal.date(byAdding: .day, value: -(n - 1), to: cal.startOfDay(for: Date())) ?? Date()
        let days = dayList.filter { $0.date >= start }.map(\.stats)
        let j = days.reduce(0) { $0 + $1.wattSeconds }, t = days.reduce(0) { $0 + $1.wattTime }
        guard t >= 60 else { return nil }
        return (j / t, j / 3600)
    }

    /// Turns Low Power on below the chosen level and off again when the charger is connected.
    private func autoLowPower(state: PowerState, percent: Int?) {
        let d = UserDefaults.standard
        let active = d.bool(forKey: Settings.autoLowPowerActive)
        if state == .battery {
            guard Settings.bool(Settings.autoLowPower, default: false), !active, !lowPower, !modeBusy,
                  PowerMode.helperInstalled, let p = percent else { return }
            let below = d.object(forKey: Settings.autoLowPowerBelow) as? Int ?? 30
            guard p <= below else { return }
            d.set(true, forKey: Settings.autoLowPowerActive)
            applyModes(battery: true, adapter: modeSettings.adapter ?? false)
            notify(title: L("auto_lp_title"), body: L("auto_lp_body", "\(p)%"))
        } else if state != .none && active {
            d.set(false, forKey: Settings.autoLowPowerActive)
            if PowerMode.helperInstalled { applyModes(battery: false, adapter: modeSettings.adapter ?? false) }
        }
    }

    /// Adds one interval of per-app energy to today's log and prunes entries older than 365 days.
    private func addAppEnergy(_ used: EnergyMonitor.Interval, at date: Date) {
        let key = DayKey.of(date)
        let isNewDay = store.appEnergy[key] == nil
        var day = store.appEnergy[key] ?? [:]
        for (name, j) in used.joules where j > 0 {
            var u = day[name] ?? AppDayUsage()
            u.j += j
            if j / used.seconds >= 0.05 { u.s += used.seconds }
            day[name] = u
            if store.appPaths[name] == nil, let p = energy.bundlePaths[name] { store.appPaths[name] = p }
        }
        store.appEnergy[key] = day
        if let i = store.sessions.lastIndex(where: { $0.isOpen }) {
            for (name, j) in used.joules where j > 0 { store.sessions[i].appJ[name, default: 0] += j }
        }
        if isNewDay, let cutoff = Calendar.current.date(byAdding: .day, value: -365, to: date) {
            let old = DayKey.of(cutoff)
            for k in store.appEnergy.keys where k < old { store.appEnergy[k] = nil }
        }
    }

    /// Per-app totals for the last `n` days (nil = all time), largest first.
    func appTotals(lastDays n: Int?) -> [AppTotal] {
        var start = ""
        if let n {
            let cal = Calendar.current
            start = DayKey.of(cal.date(byAdding: .day, value: -(n - 1), to: cal.startOfDay(for: Date())) ?? Date())
        }
        var j: [String: Double] = [:], s: [String: Double] = [:]
        for (day, apps) in store.appEnergy where day >= start {
            for (name, u) in apps { j[name, default: 0] += u.j; s[name, default: 0] += u.s }
        }
        return j.map { AppTotal(name: $0.key, joules: $0.value, seconds: s[$0.key] ?? 0) }
            .filter { $0.joules >= 1 }
            .sorted { $0.joules > $1.joules }
    }

    /// One app's daily Wh for the last `n` days (days without use are 0).
    func appDaily(_ name: String, lastDays n: Int) -> [(date: Date, wh: Double)] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        return (0..<n).reversed().compactMap { off in
            guard let d = cal.date(byAdding: .day, value: -off, to: today) else { return nil }
            return (d, (store.appEnergy[DayKey.of(d)]?[name]?.j ?? 0) / 3600)
        }
    }

    /// Battery energy of a full charge in Wh (from full charge capacity × voltage).
    var fullChargeWh: Double? { wattHours(percent: 100) }

    /// The battery session in progress (nil when plugged in).
    var openSession: Session? {
        guard details?.onBattery == true else { return nil }
        return store.sessions.last(where: { $0.isOpen })
    }

    var lastClosedSession: Session? { store.sessions.last(where: { !$0.isOpen }) }

    /// Average length of recent battery sessions (≥ 10 min), last 30 of them.
    var averageSessionSeconds: Double? {
        let s = store.sessions.filter { !$0.isOpen && $0.duration >= 600 }.suffix(30)
        guard s.count >= 2 else { return nil }
        return s.reduce(0) { $0 + $1.duration } / Double(s.count)
    }

    func refreshLowPower() {
        let on = ProcessInfo.processInfo.isLowPowerModeEnabled
        if on != lowPower { lowPower = on }
        modeQueue.async { [weak self] in
            let m = PowerMode.read()
            DispatchQueue.main.async {
                guard let self else { return }
                if m.battery != self.modeSettings.battery || m.adapter != self.modeSettings.adapter { self.modeSettings = m }
            }
        }
    }

    /// Applies both settings in the background (may show the one-time password prompt).
    func applyModes(battery: Bool, adapter: Bool, completion: ((String?) -> Void)? = nil) {
        modeBusy = true
        modeQueue.async { [weak self] in
            let r = PowerMode.apply(battery: battery, adapter: adapter)
            DispatchQueue.main.async {
                guard let self else { return }
                self.modeBusy = false
                self.lowPowerError = (r?.isEmpty ?? true) ? nil : L("helper_error", r!)
                completion?(r)
                for delay in [1.0, 3.0] {
                    DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in self?.refreshLowPower() }
                }
            }
        }
    }

    /// What the UI shows: the requested state while it is being applied, otherwise the real one.
    var shownLowPower: Bool { pendingLowPower ?? lowPower }

    /// Turns Low Power Mode on/off for the power source in use right now (battery or adapter).
    func toggleLowPower() {
        let target = !shownLowPower
        var battery = modeSettings.battery ?? false, adapter = modeSettings.adapter ?? false
        if details?.onBattery ?? false { battery = target } else { adapter = target }
        pendingLowPower = target
        pendingToken += 1
        let token = pendingToken
        applyModes(battery: battery, adapter: adapter) { [weak self] r in
            guard let self, token == self.pendingToken else { return }
            if let r, !r.isEmpty || !PowerMode.helperInstalled { self.pendingLowPower = nil; return } // failed or cancelled
            self.waitForLowPower(target, token: token, tries: 0)
        }
    }

    /// Re-checks every second (up to 15 s) until macOS reports the requested state.
    private func waitForLowPower(_ target: Bool, token: Int, tries: Int) {
        guard token == pendingToken else { return }
        refreshLowPower()
        if lowPower == target || tries >= 15 {
            pendingLowPower = nil
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            self?.waitForLowPower(target, token: token, tries: tries + 1)
        }
    }

    private func checkHeat(_ celsius: Double) {
        let limit = Settings.hotLimitCelsius
        if celsius >= limit && !hotWarned {
            hotWarned = true
            if Settings.bool(Settings.notifyHot, default: true) {
                notify(title: L("hot_title", Fmt.temperature(celsius)), body: L("hot_body"))
            }
        } else if celsius < limit - 2 {
            hotWarned = false
        }
    }

    private func calibrationReminderIfDue(now: Date) {
        guard Settings.bool(Settings.notifyCalibration, default: true) else { return }
        let defaults = UserDefaults.standard
        guard let last = defaults.object(forKey: Settings.lastCalibrationReminder) as? Date else {
            defaults.set(now, forKey: Settings.lastCalibrationReminder) // first reminder in 30 days
            return
        }
        guard now.timeIntervalSince(last) >= 30 * 86400 else { return }
        defaults.set(now, forKey: Settings.lastCalibrationReminder)
        notify(title: L("calib_title"), body: L("calib_body"))
    }

    private func weeklyReportIfDue(now: Date) {
        guard Settings.bool(Settings.notifyWeekly, default: true) else { return }
        let defaults = UserDefaults.standard
        guard let last = defaults.object(forKey: Settings.lastWeeklyReport) as? Date else {
            defaults.set(now, forKey: Settings.lastWeeklyReport) // first report one week from now
            return
        }
        guard now.timeIntervalSince(last) >= 7 * 86400 else { return }
        defaults.set(now, forKey: Settings.lastWeeklyReport)

        var lines = ["\(L("state_battery")): \(Fmt.duration(total(lastDays: 7, \.batterySeconds)))"]
        if let r = runtime(lastDays: 7).fullChargeSeconds {
            var line = "\(L("full_charge_runtime")): \(Fmt.duration(r))"
            if let c = runtimeChangeVsPreviousMonth {
                line += " (\(L("vs_first", Fmt.change(c), L("vs_prev_month"))))"
            }
            lines.append(line)
        }
        var health: [String] = []
        if let h = details?.healthPercent { health.append("\(L("health")): \(Fmt.percent(h))") }
        if let c = details?.cycleCount { health.append("\(L("charge_cycles")): \(c)") }
        if !health.isEmpty { lines.append(health.joined(separator: " · ")) }
        notify(title: L("weekly_title"), body: lines.joined(separator: "\n"))
    }

    func notify(title: String, body: String, category: String? = nil, info: [String: String] = [:]) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        if let category { content.categoryIdentifier = category }
        content.userInfo = info
        content.sound = .default
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }

    // MARK: - Reset after battery replacement

    static let resetCode = "0000"

    /// Wipes all collected data and restores default settings, keeping the language (and the
    /// Low Power helper, which lives outside the app). A backup of data.json is saved first.
    /// Returns the backup file name, or nil if the code is wrong.
    @discardableResult
    func resetAll(code: String, defaults: UserDefaults = .standard) -> String? {
        guard code.trimmingCharacters(in: .whitespaces) == Self.resetCode else { return nil }
        save()
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd-HHmmss"
        let backup = fileURL.deletingLastPathComponent()
            .appendingPathComponent("data-backup-\(f.string(from: Date())).json")
        try? FileManager.default.copyItem(at: fileURL, to: backup)

        // Settings: keep only the language and the one-time migration flag.
        let keep: Set<String> = [Settings.language, "migratedFromLegacy"]
        for key in (defaults.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "") ?? [:]).keys
        where !keep.contains(key) {
            defaults.removeObject(forKey: key)
        }
        if defaults !== UserDefaults.standard {
            for key in defaults.dictionaryRepresentation().keys where !keep.contains(key) { defaults.removeObject(forKey: key) }
        }

        // Data: start fresh; a battery session starts again if we're on battery now.
        let now = Date()
        store = Store()
        energy.reset(at: now)
        if details?.onBattery == true, let p = details?.percent {
            store.sessions.append(Session(start: now, end: now, startPercent: p, endPercent: p))
        }
        if let d = details { snapshot(d, at: now) }
        lastTick = now
        lastPercent = details?.percent
        save()
        return backup.lastPathComponent
    }

    // MARK: - Storage

    private func save() {
        lastSave = Date()
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(store) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }
}
