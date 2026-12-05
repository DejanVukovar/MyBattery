import Charts
import SwiftUI

/// Settings > Updates: how often to check and when to install.
struct UpdateScheduleRows: View {
    let enabled: Bool
    let installing: Bool
    @AppStorage(Updater.frequencyKey) private var every = 6
    @AppStorage(Updater.windowKey) private var window = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Picker(L("upd_freq"), selection: $every) {
                Text(L("upd_f4")).tag(6)
                Text(L("upd_f1")).tag(24)
                Text(L("upd_f7")).tag(168)
            }
            .disabled(!enabled)
            Picker(L("upd_when"), selection: $window) {
                Text(L("upd_any")).tag(0)
                Text(L("upd_night")).tag(1)
                Text(L("upd_morning")).tag(2)
                Text(L("upd_afternoon")).tag(3)
                Text(L("upd_evening")).tag(4)
            }
            .disabled(!installing)
            Text(L("upd_hint")).font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Overview

struct OverviewView: View {
    @ObservedObject var tracker: Tracker

    var body: some View {
        let t = tracker.today
        let d = tracker.details
        VStack(alignment: .leading, spacing: 8) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                StatCard(icon: "heart.fill", color: Accent.health, title: L("health"),
                         value: d?.healthPercent.map { "\(Int($0.rounded()))%" } ?? "–",
                         caption: conditionText(d?.condition))
                StatCard(icon: "arrow.triangle.2.circlepath", color: Accent.cycles, title: L("charge_cycles"),
                         value: d?.cycleCount.map { "\($0)" } ?? "–",
                         caption: d?.cycleCount.map { c in
                             L("of", "\(c)", "\(d!.designCycleCount)") + "\n"
                                 + (tracker.cycleEstimate.map { "≈ " + Fmt.month($0.date) } ?? L("collecting_short"))
                         } ?? "")
                StatCard(icon: "thermometer.medium", color: Accent.temperature, title: L("temperature"),
                         value: d?.temperature.map { Fmt.temperature($0) } ?? "–")
                StatCard(icon: "bolt.fill", color: Accent.power, title: L("power_w"),
                         value: d?.watts.map { Fmt.number(abs($0), digits: 1) + " W" } ?? "–",
                         caption: d?.watts.map { $0 >= 0 ? L("charging_power") : L("power_draw") } ?? "")
                StatCard(icon: "clock.fill", color: Accent.time, title: L("today_on_battery"),
                         value: Fmt.duration(t.batterySeconds),
                         caption: "\(L("asleep")) \(Fmt.duration(t.sleepSeconds))")
                StatCard(icon: "battery.25", color: Accent.discharge, title: L("discharge_cycles"),
                         value: Fmt.number(tracker.dischargeCycles, digits: 1),
                         caption: L("discharge_hint2", Fmt.number(tracker.dischargeCycles, digits: 1),
                                    Fmt.fullDate(tracker.store.firstLaunch)))
            }

            FullChargeCard(tracker: tracker)

            LowPowerBanner(tracker: tracker)
            AveragePowerCard(tracker: tracker)

            SectionTitle(L("today"))
            InfoRow(L("awake"), Fmt.duration(t.batterySeconds - t.sleepSeconds))
            InfoRow(L("asleep"), Fmt.duration(t.sleepSeconds))
            InfoRow(L("drained"), "\(Int(t.drainedPercent))%")
            InfoRow(L("charged"), "\(Int(t.chargedPercent))%")
            InfoRow(L("times_charged"), "\(t.chargeCount)")

            SectionTitle(L("usage_today"))
            UsageBar(battery: t.batterySeconds, charging: t.chargingSeconds, full: t.fullSeconds)

            SectionTitle(L("usage_30"))
            UsageBar(battery: tracker.total(lastDays: 30, \.batterySeconds),
                     charging: tracker.total(lastDays: 30, \.chargingSeconds),
                     full: tracker.total(lastDays: 30, \.fullSeconds))
        }
    }
}

func conditionText(_ c: BatteryDetails.Condition?) -> String {
    switch c {
    case .good: return L("cond_good")
    case .fair: return L("cond_fair")
    case .poor: return L("cond_poor")
    case .service: return L("cond_service")
    case nil: return ""
    }
}

/// "3 Dec 08:30–13:59", or "2 Dec 16:46 – 4 Dec 08:43" when the session went over midnight.
func sessionSpan(_ s: Session) -> String {
    Calendar.current.isDate(s.start, inSameDayAs: s.end)
        ? "\(Fmt.day(s.start)) \(Fmt.time(s.start))–\(Fmt.time(s.end))"
        : "\(Fmt.day(s.start)) \(Fmt.time(s.start)) – \(Fmt.day(s.end)) \(Fmt.time(s.end))"
}

/// Overview: how long a full charge lasts in real use (last 30 days, else all time).
struct FullChargeCard: View {
    @ObservedObject var tracker: Tracker
    var body: some View {
        let r30 = tracker.runtime(lastDays: 30)
        let r = r30.fullChargeSeconds != nil ? r30 : tracker.runtimeAllTime
        HStack(spacing: 10) {
            Image(systemName: "gauge.with.dots.needle.67percent").font(.title2).foregroundStyle(.green)
            VStack(alignment: .leading, spacing: 1) {
                Text(L("full_charge_runtime")).font(.caption).foregroundStyle(.secondary)
                Text(r.fullChargeSeconds.map { Fmt.duration($0) } ?? L("collecting_short"))
                    .font(.system(size: 20, weight: .semibold, design: .rounded))
            }
            Spacer()
            if let p = r.percentPerHour {
                VStack(alignment: .trailing, spacing: 1) {
                    Text(Fmt.number(p, digits: 1) + " %/h").font(.callout.weight(.medium)).monospacedDigit()
                    Text(L("last_30")).font(.caption2).foregroundStyle(.secondary)
                }
            }
        }
        .padding(10)
        .glassCard(cornerRadius: 12, tint: .green)
    }
}

struct BigNumber: View {
    let title: String
    let value: String
    let caption: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            Text(value).font(.system(size: 22, weight: .semibold, design: .rounded))
            Text(caption).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
        }
        .padding(10)
        .frame(maxWidth: .infinity, minHeight: 78, alignment: .topLeading)
        .glassCard(cornerRadius: 14)
    }
}

/// Horizontal bar: on battery / charging / plugged in.
struct UsageBar: View {
    let battery: Double
    let charging: Double
    let full: Double

    var body: some View {
        let total = max(1, battery + charging + full)
        VStack(alignment: .leading, spacing: 4) {
            GeometryReader { geo in
                HStack(spacing: 0) {
                    Rectangle().fill(Color.orange).frame(width: geo.size.width * battery / total)
                    Rectangle().fill(Color.green).frame(width: geo.size.width * charging / total)
                    Rectangle().fill(Color.blue.opacity(0.6)).frame(width: geo.size.width * full / total)
                }
            }
            .frame(height: 10)
            .clipShape(RoundedRectangle(cornerRadius: 5))
            .background(RoundedRectangle(cornerRadius: 5).fill(Color.secondary.opacity(0.15)))
            HStack(spacing: 10) {
                Legend(color: .orange, text: "\(L("state_battery")) \(Fmt.duration(battery))")
                Legend(color: .green, text: "\(L("state_charging")) \(Fmt.duration(charging))")
                Legend(color: .blue.opacity(0.6), text: "\(L("state_full")) \(Fmt.duration(full))")
            }
            .font(.caption2)
        }
    }
}

struct Legend: View {
    let color: Color
    let text: String
    var body: some View {
        HStack(spacing: 3) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(text).foregroundStyle(.secondary).lineLimit(1)
        }
    }
}

// MARK: - Battery details

struct BatteryView: View {
    @ObservedObject var tracker: Tracker

    var body: some View {
        if let d = tracker.details {
            VStack(alignment: .leading, spacing: 6) {
                InfoRow(L("current_charge"), "\(d.percent)%")
                InfoRow(L("power_source"), d.onBattery ? L("state_battery") : (d.isCharging ? L("state_charging") : L("state_full")))
                if d.onBattery, let m = d.timeToEmpty { InfoRow(L("mb_remaining"), Fmt.duration(Double(m) * 60)) }
                if d.isCharging, let m = d.timeToFull { InfoRow(L("mb_remaining"), Fmt.duration(Double(m) * 60)) }
                if let low = d.onBattery ? tracker.modeSettings.battery : tracker.modeSettings.adapter {
                    InfoRow(L("energy_mode"), low ? L("mode_low") : L("mode_auto"))
                }

                SectionTitle(L("health"))
                InfoRow(L("condition"), conditionText(d.condition).isEmpty ? L("unknown") : conditionText(d.condition))
                InfoRow(L("health"), d.healthPercent.map { Fmt.number($0, digits: 1) + "%" } ?? L("unknown"))
                InfoRow(L("charge_cycles"), d.cycleCount.map { L("of", "\($0)", "\(d.designCycleCount)") } ?? L("unknown"))
                InfoRow(L("capacity_now"), mah(d.currentCapacity))
                InfoRow(L("full_capacity"), mah(d.maxCapacity))
                InfoRow(L("design_capacity"), mah(d.designCapacity))

                SectionTitle(L("power_w"))
                if let w = d.watts {
                    InfoRow(w >= 0 ? L("charging_power") : L("power_draw"), Fmt.number(abs(w), digits: 1) + " W")
                }
                InfoRow(L("voltage"), d.voltage.map { Fmt.number($0, digits: 2) + " V" } ?? L("unknown"))
                InfoRow(L("amperage"), d.amperage.map { Fmt.number($0, digits: 2) + " A" } ?? L("unknown"))
                InfoRow(L("temperature"), d.temperature.map { Fmt.temperature($0) } ?? L("not_reported"))
                InfoRow(L("adapter"), adapterText(d))

                SectionTitle(L("tab_battery"))
                InfoRow(L("serial"), d.serial ?? L("unknown"))
            }
        } else {
            Text(L("no_battery")).foregroundStyle(.secondary)
        }
    }

    private func mah(_ v: Int?) -> String { v.map { "\($0) mAh" } ?? L("unknown") }

    private func adapterText(_ d: BatteryDetails) -> String {
        if d.onBattery { return L("none") }
        var parts: [String] = []
        if let w = d.adapterWatts { parts.append("\(w) W") }
        if let n = d.adapterName, !n.isEmpty { parts.append(n) }
        return parts.isEmpty ? L("state_full") : parts.joined(separator: " · ")
    }
}

// MARK: - History

private struct UsagePoint: Identifiable {
    let id = UUID()
    let day: Date
    let kind: String
    let hours: Double
}

struct HistoryView: View {
    @ObservedObject var tracker: Tracker
    @State private var curveRange = 1
    @State private var dayRange = 7

    var body: some View {
        let samples = curveSamples
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                SectionTitle(L("battery_level"))
                Spacer()
                Picker("", selection: $curveRange) {
                    Text(L("h24")).tag(1)
                    Text(L("d7")).tag(7)
                }
                .pickerStyle(.segmented).labelsHidden().frame(width: 150)
            }
            Chart(samples, id: \.t) { s in
                AreaMark(x: .value("t", s.t), y: .value("%", s.percent))
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(.linearGradient(colors: [.green.opacity(0.45), .green.opacity(0.02)],
                                                     startPoint: .top, endPoint: .bottom))
                LineMark(x: .value("t", s.t), y: .value("%", s.percent))
                    .interpolationMethod(.catmullRom)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .foregroundStyle(.green)
            }
            .animation(.easeInOut(duration: 0.4), value: curveRange)
            .chartYScale(domain: 0...100)
            .frame(height: 110)

            SectionTitle(L("power_w"))
            Chart(samples, id: \.t) { s in
                AreaMark(x: .value("t", s.t), y: .value("W", s.watts))
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(.linearGradient(colors: [Accent.power.opacity(0.35), Accent.power.opacity(0.02)],
                                                     startPoint: .bottom, endPoint: .top))
                LineMark(x: .value("t", s.t), y: .value("W", s.watts))
                    .interpolationMethod(.catmullRom)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                    .foregroundStyle(Accent.power)
                RuleMark(y: .value("0", 0)).foregroundStyle(.secondary.opacity(0.4))
            }
            .frame(height: 90)

            HStack {
                SectionTitle(L("daily_usage"))
                Spacer()
                Picker("", selection: $dayRange) {
                    Text(L("d7")).tag(7)
                    Text(L("d30")).tag(30)
                    Text(L("d365")).tag(365)
                }
                .pickerStyle(.segmented).labelsHidden().frame(width: 210)
            }
            Chart(usagePoints) { p in
                BarMark(x: .value("day", p.day, unit: .day), y: .value(L("hours"), p.hours))
                    .foregroundStyle(by: .value("kind", p.kind))
                    .cornerRadius(3)
            }
            .chartForegroundStyleScale([
                L("awake"): Color.orange,
                L("asleep"): Color.orange.opacity(0.45),
                L("state_charging"): Color.green,
                L("state_full"): Color.blue.opacity(0.6),
            ])
            .chartYAxisLabel(L("hours"))
            .frame(height: 140)

            SectionTitle(L("sessions"))
            if tracker.recentSessions.isEmpty {
                Text(L("no_sessions")).font(.callout).foregroundStyle(.secondary)
            } else {
                ForEach(tracker.recentSessions) { s in
                    Button { tracker.openSessionDetail(s) } label: {
                        HStack {
                            Text(sessionSpan(s))
                            Spacer()
                            Text(L("sess_awake_dur", Fmt.duration(s.duration))).foregroundStyle(.secondary)
                            Text("\(s.startPercent)% → \(s.endPercent)%").frame(width: 82, alignment: .trailing)
                            Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary)
                        }
                        .font(.callout.monospacedDigit())
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(L("sess_details"))
                }
            }

            SectionTitle(L("sleep_log"))
            if tracker.recentSleeps.isEmpty {
                Text(L("no_sleep")).font(.callout).foregroundStyle(.secondary)
            } else {
                ForEach(tracker.recentSleeps) { e in
                    HStack {
                        Image(systemName: e.onBattery ? "battery.50" : "powerplug")
                            .foregroundStyle(.secondary).frame(width: 18)
                        Text("\(Fmt.day(e.sleep)) \(Fmt.time(e.sleep))–\(Fmt.time(e.wake))")
                        Spacer()
                        Text(Fmt.duration(e.wake.timeIntervalSince(e.sleep))).foregroundStyle(.secondary)
                        Text(e.drained > 0 ? "−\(e.drained)%" : "0%").frame(width: 50, alignment: .trailing)
                    }
                    .font(.callout.monospacedDigit())
                }
            }
        }
    }

    private var curveSamples: [Sample] {
        let cutoff = Date().addingTimeInterval(-Double(curveRange) * 86400)
        return tracker.store.samples.filter { $0.t >= cutoff }
    }

    private var usagePoints: [UsagePoint] {
        let cal = Calendar.current
        let start = cal.startOfDay(for: Date())
        return (0..<dayRange).reversed().flatMap { offset -> [UsagePoint] in
            let day = cal.date(byAdding: .day, value: -offset, to: start) ?? start
            let s = tracker.stats(for: day)
            return [
                UsagePoint(day: day, kind: L("awake"), hours: max(0, s.batterySeconds - s.sleepSeconds) / 3600),
                UsagePoint(day: day, kind: L("asleep"), hours: s.sleepSeconds / 3600),
                UsagePoint(day: day, kind: L("state_charging"), hours: s.chargingSeconds / 3600),
                UsagePoint(day: day, kind: L("state_full"), hours: s.fullSeconds / 3600),
            ]
        }
    }
}

// MARK: - Statistics

private struct ValuePoint: Identifiable {
    let id = UUID()
    let date: Date
    let value: Int
}

struct StatsView: View {
    @ObservedObject var tracker: Tracker

    var body: some View {
        let cycles = tracker.cycleSnapshots.map { ValuePoint(date: $0.date, value: $0.value) }
        let capacity = tracker.capacityHistory.map { ValuePoint(date: $0.date, value: $0.value) }
        VStack(alignment: .leading, spacing: 6) {
            RuntimeReportView(tracker: tracker)
            Divider().padding(.vertical, 4)
            LowPowerSavingsView(tracker: tracker)
            Divider().padding(.vertical, 4)
            AveragePowerSection(tracker: tracker)
            Divider().padding(.vertical, 4)
            HabitsView(tracker: tracker)
            Divider().padding(.vertical, 4)
            RecordsView(tracker: tracker)
            Divider().padding(.vertical, 4)
            InfoRow(L("days_collected"), "\(tracker.store.days.count)")
            InfoRow(L("total_battery_time"), Fmt.duration(tracker.totalBatterySeconds))
            InfoRow(L("avg_battery_time"), tracker.avgBatteryTime30.map { Fmt.duration($0) } ?? "–")
            InfoRow(L("discharge_cycles"), Fmt.number(tracker.dischargeCycles, digits: 1))
            InfoRow(L("avg_discharge_day"), Fmt.number(tracker.avgDischargeCyclesPerDay, digits: 2))
            InfoRow(L("total_charges"), "\(tracker.store.chargeCount)")
            InfoRow(L("avg_days_cycle"), tracker.avgDaysPerCycle.map { Fmt.number($0, digits: 1) } ?? "–")
            InfoRow(L("cycles_eta_title", "\(tracker.details?.designCycleCount ?? 1000)"),
                    tracker.cycleEstimateText ?? L("collecting"))
            if let e = tracker.cycleEstimate {
                InfoRow(L("cycle_rate_title"),
                        L("cycle_rate", Fmt.number(e.perDay * 7, digits: 1), Fmt.number(1 / e.perDay, digits: 1)))
            }
            InfoRow(L("min_capacity"), tracker.minCapacity.map { "\($0) mAh" } ?? "–")
            InfoRow(L("max_capacity"), tracker.maxCapacity.map { "\($0) mAh" } ?? "–")
            InfoRow(L("cap_loss_day"), tracker.capacityLossPerDay.map { $0 > 0.05 ? Fmt.number($0, digits: 1) + " mAh" : L("no_loss_yet") } ?? L("collecting"))
            InfoRow(L("health80_title"), tracker.health80Text)

            if cycles.count < 2 {
                Text(L("not_enough_data")).font(.callout).foregroundStyle(.secondary).padding(.top, 6)
            } else {
                SectionTitle(L("cycles_over_time"))
                Chart(cycles) { p in
                    AreaMark(x: .value("day", p.date, unit: .day), y: .value("cycles", p.value))
                        .interpolationMethod(.catmullRom)
                        .foregroundStyle(.linearGradient(colors: [Accent.cycles.opacity(0.35), Accent.cycles.opacity(0.02)],
                                                         startPoint: .top, endPoint: .bottom))
                    LineMark(x: .value("day", p.date, unit: .day), y: .value("cycles", p.value))
                        .interpolationMethod(.catmullRom)
                        .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        .foregroundStyle(Accent.cycles)
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .frame(height: 100)

                SectionTitle(L("capacity_over_time"))
                Chart(capacity) { p in
                    AreaMark(x: .value("day", p.date, unit: .day), y: .value("mAh", p.value))
                        .interpolationMethod(.catmullRom)
                        .foregroundStyle(.linearGradient(colors: [Accent.health.opacity(0.35), Accent.health.opacity(0.02)],
                                                         startPoint: .top, endPoint: .bottom))
                    LineMark(x: .value("day", p.date, unit: .day), y: .value("mAh", p.value))
                        .interpolationMethod(.catmullRom)
                        .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        .foregroundStyle(Accent.health)
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .frame(height: 100)
            }
        }
    }
}

// MARK: - System

struct SystemView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let name = SystemInfo.modelName { InfoRow(L("model"), name) }
            InfoRow(L("model_id"), SystemInfo.modelIdentifier)
            InfoRow(L("computer_name"), SystemInfo.computerName)
            InfoRow(L("serial"), SystemInfo.serialNumber ?? L("unknown"))
            InfoRow(L("chip"), SystemInfo.chip)
            InfoRow(L("cores"), "\(SystemInfo.cores)")
            InfoRow(L("memory"), Fmt.bytes(SystemInfo.memory))
            InfoRow("macOS", SystemInfo.macOS)
            InfoRow(L("uptime"), Fmt.duration(SystemInfo.uptime))
        }
    }
}

// MARK: - Settings

/// The pages of Settings.
enum SettingsPage: String, CaseIterable, Identifiable {
    case general, energy, alerts, tools, updates
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .general: return "gearshape"
        case .energy: return "leaf"
        case .alerts: return "bell.badge"
        case .tools: return "wrench.and.screwdriver"
        case .updates: return "arrow.triangle.2.circlepath"
        }
    }
    var title: String {
        switch self {
        case .general: return L("set_general")
        case .energy: return L("set_energy")
        case .alerts: return L("notifications")
        case .tools: return L("tools")
        case .updates: return L("updates_title")
        }
    }
    static func visible(modeSupported: Bool) -> [SettingsPage] {
        allCases.filter { $0 != .energy || modeSupported }
    }
}

struct SettingsView: View {
    @ObservedObject var tracker: Tracker
    @AppStorage(Settings.notifyHot) private var notifyHot = true
    @AppStorage(Settings.hotLimit) private var hotLimit = 40.0
    @AppStorage(Settings.notifyCalibration) private var notifyCalibration = true
    @AppStorage(Settings.miniWindow) private var miniWindow = false
    @AppStorage(Settings.notifySleepDrain) private var notifySleepDrain = true
    @AppStorage(Settings.sleepDrainLimit) private var sleepDrainLimit = 5
    @AppStorage(Settings.autoLowPower) private var autoLowPower = false
    @AppStorage(Settings.autoLowPowerBelow) private var autoLowPowerBelow = 30
    @AppStorage(Settings.hotkeyOpen) private var hotkeyOpen = true
    @AppStorage(Settings.hotkeyOpenKey) private var hotkeyOpenKey = "B"
    @AppStorage(Settings.hotkeyLowPower) private var hotkeyLowPower = true
    @AppStorage(Settings.hotkeyLowPowerKey) private var hotkeyLowPowerKey = "L"
    @AppStorage(Settings.pdfAuto) private var pdfAuto = false
    @AppStorage(Settings.autoCheckUpdates) private var autoCheckUpdates = true
    @AppStorage(Settings.notifyAppHog) private var notifyAppHog = false
    @AppStorage(Settings.hogWatts) private var hogWatts = 5.0
    @AppStorage(Settings.hogPercent) private var hogPercent = 5.0
    @State private var hogIgnored = HogAlert.ignored
    @AppStorage(Settings.autoInstallUpdates) private var autoInstallUpdates = true
    @ObservedObject private var updater = Updater.shared
    @State private var resetAsking = false
    @State private var resetInput = ""
    @State private var resetMessage: String?
    @State private var resetFailed = false
    @State private var lowBattery = false
    @State private var lowAdapter = false
    @State private var modeSupported = false
    @State private var helperInstalled = PowerMode.helperInstalled
    @State private var modeMessage: String?
    @State private var exportMessage: String?
    @AppStorage(Settings.language) private var lang = "en"
    @AppStorage(MenuBarItems.key) private var menuItems = "symbol,percent,today"
    @AppStorage(Settings.tempUnit) private var tempUnit = "c"
    @AppStorage(Settings.notifyFull) private var notifyFull = true
    @AppStorage(Settings.notify80) private var notify80 = false
    @AppStorage(Settings.notify40) private var notify40 = false
    @AppStorage(Settings.notify20) private var notify20 = true
    @AppStorage(Settings.notify10) private var notify10 = true
    @AppStorage(Settings.notifyWeekly) private var notifyWeekly = true
    @State private var launchAtLogin = LoginItem.isEnabled
    @State private var loginError: String?

    /// One menu bar checkbox; the items are stored as a comma list in menu bar order.
    private func menuItem(_ id: String, _ title: String) -> some View {
        Toggle(title, isOn: Binding(
            get: { MenuBarItems.parse(menuItems).contains(id) },
            set: { on in
                var set = MenuBarItems.parse(menuItems)
                if on { set.insert(id) } else { set.remove(id) }
                menuItems = MenuBarItems.join(set)
            }))
        .toggleStyle(.checkbox)
        .lineLimit(1)
    }

    @AppStorage("settingsPage") private var page = SettingsPage.general.rawValue

    /// Settings are split into pages (small tabs at the top), so each fits without much scrolling.
    var body: some View {
        let pages = SettingsPage.visible(modeSupported: modeSupported)
        let current = pages.first { $0.rawValue == page } ?? .general
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 4) {
                ForEach(pages) { p in
                    Button { page = p.rawValue } label: {
                        VStack(spacing: 3) {
                            Image(systemName: p.icon).font(.system(size: 15, weight: .medium))
                            Text(p.title).font(.caption2).lineLimit(1).minimumScaleFactor(0.7)
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 6)
                        .foregroundStyle(p == current ? Color.accentColor : Color.secondary)
                        .background(RoundedRectangle(cornerRadius: 8).fill(p == current ? Color.accentColor.opacity(0.15) : Color.clear))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(p.title)
                }
            }
            Divider()
            switch current {
            case .general: generalPage
            case .energy: energyPage
            case .alerts: alertsPage
            case .tools: toolsPage
            case .updates: updatesPage
            }
        }
        .onAppear(perform: readMode)
    }

    @ViewBuilder private var generalPage: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker(L("language"), selection: $lang) {
                ForEach(Lang.allCases) { l in Text(l.nativeName).tag(l.rawValue) }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(L("menu_bar"))
                LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)],
                          alignment: .leading, spacing: 4) {
                    menuItem("symbol", L("mb_symbol"))
                    menuItem("percent", L("mb_percent"))
                    menuItem("remaining", L("mb_remaining"))
                    menuItem("today", L("mb_today"))
                    menuItem("since", L("mb_since"))
                }
            }

            Picker(L("temp_unit"), selection: $tempUnit) {
                Text("°C").tag("c")
                Text("°F").tag("f")
            }
            .pickerStyle(.segmented)

            Toggle(L("launch_at_login"), isOn: $launchAtLogin)
                .onChange(of: launchAtLogin) { on in
                    do {
                        try LoginItem.set(on)
                        loginError = nil
                    } catch {
                        loginError = L("login_error", error.localizedDescription)
                        launchAtLogin = LoginItem.isEnabled
                    }
                }
            if let loginError { Text(loginError).font(.caption).foregroundStyle(.red) }

            SectionTitle(L("hotkeys_title"))
            hotkeyRow(L("hotkey_open"), on: $hotkeyOpen, key: $hotkeyOpenKey)
            hotkeyRow(L("hotkey_lp"), on: $hotkeyLowPower, key: $hotkeyLowPowerKey)
        }
    }

    @ViewBuilder private var energyPage: some View {
        VStack(alignment: .leading, spacing: 10) {
            if modeSupported {
                SectionTitle(L("energy_mode"))
                Picker(L("state_battery"), selection: $lowBattery) {
                    Text(L("mode_auto")).tag(false)
                    Text(L("mode_low")).tag(true)
                }
                .pickerStyle(.segmented)
                Picker(L("on_adapter"), selection: $lowAdapter) {
                    Text(L("mode_auto")).tag(false)
                    Text(L("mode_low")).tag(true)
                }
                .pickerStyle(.segmented)
                Button(L("mode_apply")) { applyMode() }
                Toggle(L("auto_lp"), isOn: $autoLowPower)
                    .onChange(of: autoLowPower) { on in
                        // The helper is needed to switch without a password; install it now if missing.
                        if on && !PowerMode.helperInstalled {
                            tracker.applyModes(battery: tracker.modeSettings.battery ?? false,
                                               adapter: tracker.modeSettings.adapter ?? false) { _ in
                                helperInstalled = PowerMode.helperInstalled
                                if !helperInstalled { autoLowPower = false }
                            }
                        }
                    }
                if autoLowPower {
                    Picker(L("auto_lp_below", ""), selection: $autoLowPowerBelow) {
                        ForEach([10, 20, 30, 40, 50], id: \.self) { Text("\($0)%").tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .padding(.leading, 20)
                    Text(L("auto_lp_hint")).font(.caption).foregroundStyle(.secondary).padding(.leading, 20)
                }
                Text(helperInstalled ? L("helper_installed") : L("helper_hint"))
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if helperInstalled || PowerMode.legacyHelperInstalled {
                    Button(L("helper_uninstall")) {
                        let r = PowerMode.uninstall() // runs the password prompt; app waits only for this click
                        helperInstalled = PowerMode.helperInstalled
                        modeMessage = (r?.isEmpty ?? true) ? nil : r
                    }
                }
                if let modeMessage { Text(modeMessage).font(.caption).foregroundStyle(.red) }
            }
        }
    }

    @ViewBuilder private var alertsPage: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(L("notifications"))
            Toggle(L("notify_full"), isOn: $notifyFull)
            Toggle(L("notify_rise", "80"), isOn: $notify80)
            Toggle(L("notify_drop", "40"), isOn: $notify40)
            Toggle(L("notify_drop", "20"), isOn: $notify20)
            Toggle(L("notify_drop", "10"), isOn: $notify10)
            Toggle(L("notify_weekly"), isOn: $notifyWeekly)
            Toggle(L("notify_calibration"), isOn: $notifyCalibration)
            Toggle(L("notify_sleep_drain"), isOn: $notifySleepDrain)
            if notifySleepDrain {
                Stepper(value: $sleepDrainLimit, in: 2...30, step: 1) {
                    Text("\(L("hot_limit")): \(sleepDrainLimit)%")
                }
                .padding(.leading, 20)
            }
            Toggle(L("notify_app_hog"), isOn: $notifyAppHog)
            if notifyAppHog {
                VStack(alignment: .leading, spacing: 4) {
                    Stepper(value: $hogWatts, in: 1...30, step: 1) {
                        Text(L("hog_watts", Fmt.number(hogWatts, digits: 0) + " W"))
                    }
                    Stepper(value: $hogPercent, in: 1...20, step: 1) {
                        Text(L("hog_pct", Fmt.percent(hogPercent)))
                    }
                    if !hogIgnored.isEmpty {
                        Text(L("hog_ignored")).font(.caption).foregroundStyle(.secondary).padding(.top, 2)
                        ForEach(hogIgnored, id: \.self) { name in
                            HStack {
                                Text(name).font(.callout)
                                Spacer()
                                Button(L("remove")) {
                                    HogAlert.ignored.removeAll { $0 == name }
                                    hogIgnored = HogAlert.ignored
                                }
                                .buttonStyle(.borderless)
                            }
                        }
                    }
                }
                .padding(.leading, 20)
                .onAppear { hogIgnored = HogAlert.ignored }
            }
            Toggle(L("notify_hot"), isOn: $notifyHot)
            if notifyHot {
                Stepper(value: $hotLimit, in: 30...60, step: 1) {
                    Text("\(L("hot_limit")): \(Fmt.temperature(hotLimit))")
                }
                .padding(.leading, 20)
            }
        }
    }

    @ViewBuilder private var toolsPage: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(L("tools"))
            Toggle(L("mini_window"), isOn: $miniWindow)
                .onChange(of: miniWindow) { on in MiniWindow.shared.setVisible(on) }
            Button(L("export_csv")) {
                do {
                    if let url = try tracker.exportWithPanel() { exportMessage = L("export_done", url.lastPathComponent) }
                } catch {
                    exportMessage = error.localizedDescription
                }
            }
            if let exportMessage { Text(exportMessage).font(.caption).foregroundStyle(.secondary) }
            Button(L("pdf_report")) {
                if let url = tracker.savePDFWithPanel() { exportMessage = L("export_done", url.lastPathComponent) }
            }
            Toggle(L("pdf_auto"), isOn: $pdfAuto)
            if pdfAuto {
                Text(L("pdf_auto_hint")).font(.caption).foregroundStyle(.secondary).padding(.leading, 20)
                    .fixedSize(horizontal: false, vertical: true)
            }

            SectionTitle(L("reset_title"))
            if resetAsking {
                HStack {
                    SecureField(L("reset_code"), text: $resetInput)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 110)
                        .onSubmit(doReset)
                    Button(L("reset_confirm"), role: .destructive, action: doReset)
                    Button(L("cancel")) { resetAsking = false; resetInput = ""; resetMessage = nil }
                }
            } else {
                Button(L("reset_button")) { resetAsking = true; resetMessage = nil }
            }
            if let resetMessage {
                Text(resetMessage).font(.caption)
                    .foregroundStyle(resetFailed ? Color.red : Color.green)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(L("reset_note")).font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder private var updatesPage: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(L("updates_title"))
            InfoRow(L("version"), Updater.displayVersion)
            Toggle(L("auto_check"), isOn: $autoCheckUpdates)
            Toggle(L("auto_install"), isOn: $autoInstallUpdates).disabled(!autoCheckUpdates)
            UpdateScheduleRows(enabled: autoCheckUpdates, installing: autoCheckUpdates && autoInstallUpdates)
            HStack {
                Button(L("check_now")) { Task { await updater.check(installIfFound: false) } }
                    .disabled(updater.status == .checking || updater.status == .installing)
                if case .available = updater.status {
                    Button(L("install_now")) { Task { await updater.install() } }.buttonStyle(.borderedProminent)
                }
            }
            Group {
                switch updater.status {
                case .checking: Text(L("checking"))
                case .upToDate: Text(L("up_to_date"))
                case .available(let v): Text(L("update_available", v))
                case .installing: Text(L("updating"))
                case .failed(let m): Text(m).foregroundStyle(.red)
                case .idle: EmptyView()
                }
            }
            .font(.caption).fixedSize(horizontal: false, vertical: true)
            if let last = updater.lastCheck {
                Text(L("last_check", "\(Fmt.day(last)) \(Fmt.time(last))")).font(.caption2).foregroundStyle(.secondary)
            }
        }
    }

    private func hotkeyRow(_ title: String, on: Binding<Bool>, key: Binding<String>) -> some View {
        HStack {
            Toggle(title, isOn: on)
            Spacer()
            Text("⌃⌥").foregroundStyle(.secondary)
            Picker("", selection: key) {
                ForEach(HotKeys.letters.keys.sorted(), id: \.self) { Text($0).tag($0) }
            }
            .labelsHidden()
            .frame(width: 60)
        }
        .onChange(of: on.wrappedValue) { _ in HotKeys.shared.register() }
        .onChange(of: key.wrappedValue) { _ in HotKeys.shared.register() }
    }

    private func doReset() {
        if let backup = tracker.resetAll(code: resetInput) {
            resetFailed = false
            resetMessage = L("reset_done", backup)
            resetAsking = false
            HotKeys.shared.register()              // shortcuts back to their defaults
            MiniWindow.shared.setVisible(false)    // mini window is off by default
        } else {
            resetFailed = true
            resetMessage = L("reset_wrong")
        }
        resetInput = ""
    }

    private func readMode() {
        modeSupported = PowerMode.isSupported
        lowBattery = tracker.modeSettings.battery ?? false
        lowAdapter = tracker.modeSettings.adapter ?? false
        helperInstalled = PowerMode.helperInstalled
    }

    private func applyMode() {
        tracker.applyModes(battery: lowBattery, adapter: lowAdapter) { r in
            helperInstalled = PowerMode.helperInstalled
            modeMessage = (r?.isEmpty ?? true) ? nil : L("helper_error", r!)
            // The helper applies the change within a moment; read back the real state.
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { readMode() }
        }
    }
}

// MARK: - About

struct AboutView: View {
    @State private var copied = false

    var body: some View {
        VStack(spacing: 10) {
            Image(nsImage: NSApplication.shared.applicationIconImage)
                .resizable()
                .frame(width: 64, height: 64)
                .padding(.top, 8)
            Text(SystemInfo.appName).font(.title2.weight(.semibold))
            Text("\(L("version")) \(SystemInfo.appVersion)").font(.callout).foregroundStyle(.secondary)
            Text(L("about_desc"))
                .font(.callout).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Text(L("created_by", SystemInfo.author)).font(.headline).padding(.top, 4)

            Divider().padding(.vertical, 4)

            Text(L("contact")).font(.caption).foregroundStyle(.secondary)
            HStack(spacing: 8) {
                Text(SystemInfo.email).textSelection(.enabled)
                Button {
                    if let url = URL(string: "mailto:\(SystemInfo.email)?subject=My%20Battery") {
                        NSWorkspace.shared.open(url)
                    }
                } label: { Image(systemName: "envelope") }
                .buttonStyle(.borderless)
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(SystemInfo.email, forType: .string)
                    copied = true
                } label: { Image(systemName: copied ? "checkmark" : "doc.on.doc") }
                .buttonStyle(.borderless)
            }
            Link(destination: SystemInfo.facebook) {
                Label("Facebook", systemImage: "person.2.fill")
            }
            .font(.callout)


            Text("© 2026 \(SystemInfo.author). \(L("rights"))")
                .font(.caption2).foregroundStyle(.secondary).padding(.top, 8)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Runtime report

private struct MonthPoint: Identifiable {
    let id = UUID()
    let month: Date
    let hours: Double
}

struct RuntimeReportView: View {
    @ObservedObject var tracker: Tracker

    var body: some View {
        let week = tracker.runtime(lastDays: 7)
        let month = tracker.runtime(lastDays: 30)
        let all = tracker.runtimeAllTime
        let months = tracker.monthlyRuntime
        VStack(alignment: .leading, spacing: 6) {
            SectionTitle(L("runtime_report"))
            Text(L("runtime_hint")).font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
                BigNumber(title: L("full_charge_runtime"),
                          value: week.fullChargeSeconds.map { Fmt.duration($0) } ?? "–",
                          caption: L("last_7"))
                BigNumber(title: L("drain_rate"),
                          value: week.percentPerHour.map { Fmt.number($0, digits: 1) + " %/h" } ?? "–",
                          caption: L("last_7"))
            }
            if !week.isReliable {
                Text(L("not_enough_runtime")).font(.caption).foregroundStyle(.secondary)
            }
            row(L("last_30"), month)
            row(L("all_time"), all)

            if !months.isEmpty {
                SectionTitle(L("by_month"))
                if months.count > 1 {
                    Chart(months.map { MonthPoint(month: $0.month, hours: ($0.estimate.fullChargeSeconds ?? 0) / 3600) }) { p in
                        BarMark(x: .value("month", p.month, unit: .month), y: .value(L("hours"), p.hours))
                            .cornerRadius(4)
                            .foregroundStyle(.linearGradient(colors: [.teal, .teal.opacity(0.5)], startPoint: .top, endPoint: .bottom))
                    }
                    .chartYAxisLabel(L("hours"))
                    .frame(height: 100)
                }
                let first = months[0]
                ForEach(months.reversed(), id: \.month) { m in
                    HStack {
                        Text(Fmt.month(m.month))
                        Spacer()
                        Text(m.estimate.fullChargeSeconds.map { Fmt.duration($0) } ?? "–")
                        Text(changeText(m.estimate, first: first))
                            .foregroundStyle(.secondary)
                            .frame(width: 150, alignment: .trailing)
                    }
                    .font(.callout.monospacedDigit())
                }
            }
        }
    }

    private func row(_ title: String, _ e: RuntimeEstimate) -> some View {
        InfoRow(title, e.fullChargeSeconds.map { s in
            Fmt.duration(s) + (e.percentPerHour.map { " · " + Fmt.number($0, digits: 1) + " %/h" } ?? "")
        } ?? "–")
    }

    private func changeText(_ e: RuntimeEstimate, first: (month: Date, estimate: RuntimeEstimate)) -> String {
        guard let v = e.fullChargeSeconds, let base = first.estimate.fullChargeSeconds,
              e.fullChargeSeconds != nil, base > 0 else { return "" }
        if v == base { return "" }
        return L("vs_first", Fmt.change((v / base - 1) * 100), Fmt.month(first.month))
    }
}

// MARK: - Apps

struct AppsView: View {
    @ObservedObject var tracker: Tracker
    @ObservedObject var energy: EnergyMonitor
    /// 0 = live (since unplugged), otherwise number of days; -1 = all time.
    @State private var period = 1
    @State private var selected: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Picker("", selection: $period) {
                Text(L("apps_live")).tag(0)
                Text(L("today")).tag(1)
                Text(L("d7")).tag(7)
                Text(L("d30")).tag(30)
                Text(L("all_time")).tag(-1)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .onChange(of: period) { _ in selected = nil }

            if period == 0 {
                liveList
            } else if let name = selected {
                AppDetailView(tracker: tracker, name: name) { selected = nil }
            } else {
                logList
            }
        }
        .animation(.easeInOut(duration: 0.2), value: selected)
    }

    // MARK: Log (saved per day)

    @ViewBuilder private var logList: some View {
        let totals = tracker.appTotals(lastDays: period == -1 ? nil : period)
        Text(L("apps_log_hint")).font(.caption).foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        if totals.isEmpty {
            Text(L("apps_log_empty")).font(.callout).foregroundStyle(.secondary).padding(.top, 6)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            let sum = max(1, totals.reduce(0) { $0 + $1.joules })
            let full = tracker.fullChargeWh
            ForEach(totals.prefix(30)) { a in
                Button { selected = a.name } label: {
                    HStack(spacing: 8) {
                        AppIcon(path: tracker.store.appPaths[a.name]).frame(width: 22, height: 22)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(a.name).lineLimit(1)
                                Spacer()
                                Text(Fmt.number(a.wh, digits: 2) + " Wh").monospacedDigit()
                                Text(Fmt.percent(a.joules / sum * 100))
                                    .monospacedDigit().foregroundStyle(.secondary)
                                    .frame(width: 44, alignment: .trailing)
                            }
                            GeometryReader { g in
                                Capsule().fill(Color.orange.gradient)
                                    .frame(width: max(2, g.size.width * a.joules / (totals.first?.joules ?? 1)), height: 4)
                            }
                            .frame(height: 4)
                            HStack(spacing: 6) {
                                Text("\(L("active_time")): \(Fmt.duration(a.seconds))")
                                if let full, full > 0 {
                                    Text("· " + L("pct_battery", Fmt.percent(a.wh / full * 100, digits: 1)))
                                }
                            }
                            .font(.caption2).foregroundStyle(.secondary)
                        }
                        Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary)
                    }
                    .font(.callout)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.vertical, 2)
            }
        }
    }

    // MARK: Live (since unplugged)

    @ViewBuilder private var liveList: some View {
        Text(L("apps_hint")).font(.caption).foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        if tracker.details?.onBattery == false {
            Text(L("apps_plugged")).font(.caption).foregroundStyle(.orange)
        }
        if energy.apps.isEmpty {
            Text(L("apps_empty")).font(.callout).foregroundStyle(.secondary).padding(.top, 6)
        } else {
            HStack {
                Text(L("apps_app"))
                Spacer()
                Text(L("apps_now")).frame(width: 70, alignment: .trailing)
                Text(L("apps_since")).frame(width: 100, alignment: .trailing)
            }
            .font(.caption).foregroundStyle(.secondary).padding(.top, 4)
            let maxJ = max(1, energy.apps.map(\.joules).max() ?? 1)
            ForEach(energy.apps) { a in
                HStack(spacing: 8) {
                    AppIcon(path: energy.bundlePaths[a.name] ?? tracker.store.appPaths[a.name]).frame(width: 20, height: 20)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text(a.name).lineLimit(1)
                            Spacer()
                            Text(Fmt.number(a.watts, digits: 2) + " W").frame(width: 70, alignment: .trailing)
                            Text(Fmt.number(a.joules / 3600, digits: 2) + " Wh").frame(width: 100, alignment: .trailing)
                        }
                        GeometryReader { g in
                            Capsule().fill(Color.orange.opacity(0.7)).frame(width: g.size.width * a.joules / maxJ, height: 3)
                        }
                        .frame(height: 3)
                    }
                }
                .font(.callout.monospacedDigit())
            }
        }
        if let since = energy.since {
            Text(L("apps_since_time", Fmt.day(since) + " " + Fmt.time(since)))
                .font(.caption2).foregroundStyle(.secondary).padding(.top, 4)
        }
    }
}

/// Icon of an app bundle (cached), or a generic symbol for processes without one.
struct AppIcon: View {
    let path: String?
    private static var cache: [String: NSImage] = [:]

    var body: some View {
        if let path, let img = Self.icon(path) {
            Image(nsImage: img).resizable().interpolation(.high)
        } else {
            Image(systemName: "gearshape.fill").resizable().scaledToFit().padding(3).foregroundStyle(.secondary)
        }
    }

    private static func icon(_ path: String) -> NSImage? {
        if let i = cache[path] { return i }
        guard FileManager.default.fileExists(atPath: path) else { return nil }
        let i = NSWorkspace.shared.icon(forFile: path)
        cache[path] = i
        return i
    }
}

private struct AppDayPoint: Identifiable {
    let id = UUID()
    let day: Date
    let wh: Double
}

/// One app's daily history (last 30 days).
struct AppDetailView: View {
    @ObservedObject var tracker: Tracker
    let name: String
    let onClose: () -> Void

    var body: some View {
        let daily = tracker.appDaily(name, lastDays: 30)
        let month = tracker.appTotals(lastDays: 30).first { $0.name == name }
        let all = tracker.appTotals(lastDays: nil).first { $0.name == name }
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                AppIcon(path: tracker.store.appPaths[name]).frame(width: 34, height: 34)
                Text(name).font(.title3.weight(.semibold)).lineLimit(1)
                Spacer()
                Button { onClose() } label: { Image(systemName: "xmark.circle.fill").font(.title3) }
                    .buttonStyle(.plain).foregroundStyle(.secondary).help(L("close"))
            }
            SectionTitle(L("app_daily"))
            Chart(daily.map { AppDayPoint(day: $0.date, wh: $0.wh) }) { p in
                BarMark(x: .value("day", p.day, unit: .day), y: .value("Wh", p.wh))
                    .cornerRadius(3)
                    .foregroundStyle(.linearGradient(colors: [.orange, .orange.opacity(0.45)], startPoint: .top, endPoint: .bottom))
            }
            .chartYAxisLabel("Wh")
            .frame(height: 130)
            InfoRow(L("today"), daily.last.map { Fmt.number($0.wh, digits: 2) + " Wh" } ?? "–")
            InfoRow(L("last_30"), month.map { usage($0) } ?? "–")
            InfoRow(L("all_time"), all.map { usage($0) } ?? "–")
            InfoRow(L("active_time"), all.map { Fmt.duration($0.seconds) } ?? "–")
        }
    }

    private func usage(_ t: AppTotal) -> String {
        var s = Fmt.number(t.wh, digits: 2) + " Wh"
        if let full = tracker.fullChargeWh, full > 0 { s += " · " + L("pct_battery", Fmt.percent(t.wh / full * 100, digits: 1)) }
        return s
    }
}

// MARK: - Low Power savings

/// Small card on Overview: "Low Power saved you +1h 20m today".
struct LowPowerBanner: View {
    @ObservedObject var tracker: Tracker

    var body: some View {
        let today = tracker.lowPowerToday
        let month = tracker.lowPowerMonth
        if today.hasData || month.hasData {
            let useToday = today.extraSeconds >= 60
            let s = useToday ? today : month
            HStack(spacing: 10) {
                Image(systemName: "leaf.fill")
                    .font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Color.yellow.gradient))
                VStack(alignment: .leading, spacing: 1) {
                    Text(L("lp_card", "+" + Fmt.duration(s.extraSeconds)))
                        .font(.callout.weight(.semibold)).numericTransition()
                    Text(useToday ? L("today") : L("this_month"))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(10)
            .glassCard(cornerRadius: 14, tint: .yellow)
        }
    }
}

private struct SavingsPoint: Identifiable {
    let id = UUID()
    let month: Date
    let hours: Double
}

struct LowPowerSavingsView: View {
    @ObservedObject var tracker: Tracker

    var body: some View {
        let month = tracker.lowPowerMonth
        let all = tracker.lowPowerAllTime
        VStack(alignment: .leading, spacing: 6) {
            SectionTitle(L("lp_savings"))
            Text(L("lp_hint")).font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if !all.hasData {
                Text(L("lp_collecting")).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                HStack(spacing: 10) {
                    StatCard(icon: "leaf.fill", color: .yellow, title: L("extra_time"),
                             value: "+" + Fmt.duration(month.extraSeconds), caption: L("this_month"))
                    StatCard(icon: "bolt.heart.fill", color: .green, title: L("energy_saved"),
                             value: energyText(all), caption: L("full_charges_saved", Fmt.number(all.savedPercent / 100, digits: 1)))
                }
                if let r = all.reduction {
                    Text(L("lp_less", Fmt.number(r, digits: 0) + "%")).font(.callout.weight(.medium))
                }
                row(L("today"), tracker.lowPowerToday)
                row(L("this_month"), month)
                row(L("this_year"), tracker.lowPowerYear)
                row(L("all_time"), all)
                InfoRow(L("lp_time"), Fmt.duration(all.lowPowerSeconds))

                let points = tracker.lowPowerByMonth.map { SavingsPoint(month: $0.month, hours: $0.hours) }
                if points.count > 1 {
                    SectionTitle(L("by_month"))
                    Chart(points) { p in
                        BarMark(x: .value("month", p.month, unit: .month), y: .value(L("hours"), p.hours))
                            .cornerRadius(4)
                            .foregroundStyle(.linearGradient(colors: [.yellow, .orange.opacity(0.7)],
                                                             startPoint: .top, endPoint: .bottom))
                    }
                    .chartYAxisLabel(L("hours"))
                    .frame(height: 100)
                }
            }
        }
    }

    private func energyText(_ s: LowPowerSavings) -> String {
        if let wh = tracker.wattHours(percent: s.savedPercent) { return Fmt.number(wh, digits: 1) + " Wh" }
        return Fmt.number(s.savedPercent, digits: 0) + "%"
    }

    private func row(_ title: String, _ s: LowPowerSavings) -> some View {
        InfoRow(title, "+" + Fmt.duration(s.extraSeconds) + " · " + energyText(s))
    }
}

// MARK: - Average power

struct AveragePowerCard: View {
    @ObservedObject var tracker: Tracker

    var body: some View {
        let today = tracker.averagePower(lastDays: 1)
        let week = tracker.averagePower(lastDays: 7)
        let month = tracker.averagePower(lastDays: 30)
        if today != nil || week != nil {
            HStack(spacing: 10) {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Accent.power.gradient))
                VStack(alignment: .leading, spacing: 1) {
                    Text(L("avg_power")).font(.caption).foregroundStyle(.secondary)
                    HStack(spacing: 12) {
                        cell(L("today"), today)
                        cell(L("last_7"), week)
                        cell(L("last_30"), month)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(10)
            .glassCard(cornerRadius: 14, tint: Accent.power)
        }
    }

    private func cell(_ title: String, _ v: (watts: Double, wh: Double)?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(v.map { Fmt.number($0.watts, digits: 1) + " W" } ?? "–")
                .font(.system(size: 15, weight: .semibold, design: .rounded)).numericTransition()
            Text(title).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
        }
    }
}

private struct PowerDay: Identifiable {
    let id = UUID()
    let day: Date
    let watts: Double
}

struct AveragePowerSection: View {
    @ObservedObject var tracker: Tracker

    var body: some View {
        let points: [PowerDay] = tracker.dayList.suffix(30).compactMap { e in
            e.stats.wattTime >= 60 ? PowerDay(day: e.date, watts: e.stats.wattSeconds / e.stats.wattTime) : nil
        }
        VStack(alignment: .leading, spacing: 6) {
            SectionTitle(L("avg_power"))
            Text(L("avg_power_hint")).font(.caption).foregroundStyle(.secondary)
            row(L("today"), tracker.averagePower(lastDays: 1))
            row(L("last_7"), tracker.averagePower(lastDays: 7))
            row(L("last_30"), tracker.averagePower(lastDays: 30))
            if !points.isEmpty {
                SectionTitle(L("avg_power_daily"))
                Chart(points) { p in
                    BarMark(x: .value("day", p.day, unit: .day), y: .value("W", p.watts))
                        .cornerRadius(3)
                        .foregroundStyle(.linearGradient(colors: [Accent.power, Accent.power.opacity(0.45)],
                                                         startPoint: .top, endPoint: .bottom))
                }
                .chartYAxisLabel("W")
                .frame(height: 100)
            }
        }
    }

    private func row(_ title: String, _ v: (watts: Double, wh: Double)?) -> some View {
        InfoRow(title, v.map { Fmt.number($0.watts, digits: 1) + " W · " + L("wh_used", Fmt.number($0.wh, digits: 1)) } ?? "–")
    }
}

// MARK: - Since unplugged

/// Under the ring: "On battery: 1h 20m · 70% → 52%" (live), or the last time on battery when plugged in.
struct SinceUnplugView: View {
    @ObservedObject var tracker: Tracker

    var body: some View {
        Button { tracker.detailSessionID = nil; tracker.showSessionDetail.toggle() } label: { content }
            .buttonStyle(.plain)
            .help(L("sess_details"))
    }

    @ViewBuilder private var content: some View {
        if let s = tracker.openSession {
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                card(title: L("state_battery"), icon: "battery.75", tint: .green,
                     duration: s.elapsed(at: ctx.date), off: s.offSeconds, total: s.total(at: ctx.date),
                     from: s.startPercent, to: tracker.details?.percent ?? s.endPercent,
                     when: L("started_at", stamp(s.start)), live: true)
            }
        } else if let s = tracker.lastClosedSession, s.duration >= 60 {
            card(title: L("last_session"), icon: "clock.arrow.circlepath", tint: nil,
                 duration: s.awakeSeconds, off: s.offSeconds, total: s.totalSeconds,
                 from: s.startPercent, to: s.endPercent,
                 when: "\(stamp(s.start)) – \(Fmt.time(s.end))", live: false)
        }
    }

    private func card(title: String, icon: String, tint: Color?, duration: Double, off: Double, total: Double,
                      from: Int, to: Int, when: String, live: Bool) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Image(systemName: icon).foregroundStyle(tint ?? .secondary)
                Text(title).foregroundStyle(.secondary)
                Spacer()
                Text(when).font(.caption).foregroundStyle(.secondary)
                Image(systemName: tracker.showSessionDetail ? "chevron.up" : "chevron.right")
                    .font(.caption2).foregroundStyle(.tertiary)
            }
            .font(.caption.weight(.semibold))
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(live ? clock(duration) : Fmt.duration(duration))
                    .font(.system(size: 20, weight: .semibold, design: .rounded)).monospacedDigit()
                Text("·").foregroundStyle(.secondary)
                Text("\(from)% → \(to)%")
                    .font(.system(size: 20, weight: .semibold, design: .rounded)).monospacedDigit()
                Spacer(minLength: 0)
            }
            Text("\(L("sess_awake")) \(Fmt.duration(duration)) · \(L("sess_off")) \(Fmt.duration(off)) · \(L("sess_total")) \(Fmt.duration(total))")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Color.primary.opacity(0.72))
                .lineLimit(2).minimumScaleFactor(0.9)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .frame(maxWidth: .infinity)
        .glassCard(cornerRadius: 14, tint: tint)
    }

    private func stamp(_ d: Date) -> String {
        Calendar.current.isDateInToday(d) ? Fmt.time(d) : "\(Fmt.day(d)) \(Fmt.time(d))"
    }

    /// 1:05:09
    private func clock(_ s: Double) -> String {
        let t = max(0, Int(s))
        return String(format: "%d:%02d:%02d", t / 3600, (t % 3600) / 60, t % 60)
    }
}
