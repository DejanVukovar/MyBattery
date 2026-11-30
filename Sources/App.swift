import ServiceManagement
import SwiftUI

@main
struct MyBatteryApp: App {
    @StateObject private var tracker = Tracker()

    init() {
        Migration.run() // before anything reads settings or data
    }
    @AppStorage(Settings.menuBarStyle) private var style = "percentToday"
    @AppStorage(Settings.language) private var lang = "en"

    var body: some Scene {
        MenuBarExtra {
            ContentView(tracker: tracker)
        } label: {
            menuBarLabel
        }
        .menuBarExtraStyle(.window)
    }

    @ViewBuilder private var menuBarLabel: some View {
        let d = tracker.details
        let percent = d.map { "\($0.percent)%" } ?? ""
        let today = Fmt.duration(tracker.today.batterySeconds)
        switch style {
        case "symbol":
            menuIcon(d)
        case "percent":
            Text(percent)
        case "symbolPercent":
            HStack(spacing: 3) { menuIcon(d); Text(percent) }
        case "remaining":
            HStack(spacing: 3) { menuIcon(d); Text(remainingShort(d)) }
        case "since":
            HStack(spacing: 3) { menuIcon(d); Text(tracker.openSession.map { Fmt.duration($0.elapsed(at: Date())) } ?? percent) }
        case "today":
            HStack(spacing: 3) { menuIcon(d); Text(today) }
        case "percentRemaining":
            HStack(spacing: 3) { menuIcon(d); Text(percentAndRemaining(d)) }
        case "percentSince":
            HStack(spacing: 3) {
                menuIcon(d)
                Text(tracker.openSession.map { "\(percent) · " + Fmt.clock(minutes: Int($0.elapsed(at: Date()) / 60)) } ?? percent)
            }
        default:
            HStack(spacing: 3) { menuIcon(d); Text("\(percent) · \(today)") }
        }
    }

    /// Battery symbol; yellow (like on iPhone) while Low Power Mode is on.
    private func menuIcon(_ d: BatteryDetails?) -> Image {
        let name = batterySymbol(d)
        guard tracker.lowPower,
              let base = NSImage(systemSymbolName: name, accessibilityDescription: nil),
              let img = base.withSymbolConfiguration(.init(pointSize: 13, weight: .regular)
                .applying(.init(paletteColors: [.systemYellow])))
        else { return Image(systemName: name) }
        img.isTemplate = false
        return Image(nsImage: img)
    }

    /// "72% · 3:40": time to empty on battery, time to full while charging, just % when full.
    private func percentAndRemaining(_ d: BatteryDetails?) -> String {
        guard let d else { return "" }
        if d.onBattery, let m = d.timeToEmpty { return "\(d.percent)% · \(Fmt.clock(minutes: m))" }
        if d.isCharging, let m = d.timeToFull { return "\(d.percent)% · \(Fmt.clock(minutes: m))" }
        return "\(d.percent)%"
    }

    private func remainingShort(_ d: BatteryDetails?) -> String {
        guard let d else { return "" }
        if d.onBattery, let m = d.timeToEmpty { return Fmt.clock(minutes: m) }
        if d.isCharging, let m = d.timeToFull { return Fmt.clock(minutes: m) }
        return "\(d.percent)%"
    }
}

func batterySymbol(_ d: BatteryDetails?) -> String {
    guard let d else { return "powerplug" }
    if d.isCharging { return "battery.100.bolt" }
    switch d.percent {
    case ..<13: return "battery.0"
    case ..<38: return "battery.25"
    case ..<63: return "battery.50"
    case ..<88: return "battery.75"
    default: return "battery.100"
    }
}

enum Tab: String, CaseIterable, Identifiable {
    case overview, battery, history, apps, stats, system, settings, about
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .overview: return "gauge.with.dots.needle.bottom.50percent"
        case .battery: return "battery.75"
        case .history: return "chart.xyaxis.line"
        case .apps: return "bolt"
        case .stats: return "list.number"
        case .system: return "laptopcomputer"
        case .settings: return "gearshape"
        case .about: return "info.circle"
        }
    }
    var titleKey: String { "tab_\(rawValue)" }
}

struct ContentView: View {
    @ObservedObject var tracker: Tracker
    @AppStorage(Settings.language) private var lang = "en"
    @State private var tab: Tab = .overview

    var body: some View {
        VStack(spacing: 12) {
            HeaderView(tracker: tracker)
                .id("header-\(lang)")

            Picker("", selection: $tab) {
                ForEach(Tab.allCases) { t in
                    Image(systemName: t.icon).help(L(t.titleKey)).tag(t)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            Text(tracker.showSessionDetail ? L("sess_title") : L(tab.titleKey))
                .font(.headline)
                .frame(maxWidth: .infinity, alignment: .leading)
                .animation(nil, value: tab)

            ScrollView {
                if tracker.showSessionDetail {
                    SessionDetailView(tracker: tracker)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.trailing, 6)
                        .transition(.opacity.combined(with: .move(edge: .trailing)))
                } else {
                Group {
                    switch tab {
                    case .overview: OverviewView(tracker: tracker)
                    case .battery: BatteryView(tracker: tracker)
                    case .history: HistoryView(tracker: tracker)
                    case .stats: StatsView(tracker: tracker)
                    case .system: SystemView()
                    case .apps: AppsView(tracker: tracker, energy: tracker.energy)
                    case .settings: SettingsView(tracker: tracker)
                    case .about: AboutView()
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.trailing, 6)
                .id(tab)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
            }
            .frame(height: 400)
            .animation(.easeInOut(duration: 0.25), value: tracker.showSessionDetail)
            .onChange(of: tab) { _ in tracker.showSessionDetail = false }
            .animation(.easeInOut(duration: 0.25), value: tab)
            .id("content-\(lang)")

            Divider()
            HStack(spacing: 6) {
                Text("\(SystemInfo.appName) · \(SystemInfo.author)")
                    .font(.caption2).foregroundStyle(.secondary)
                VersionButton()
                Spacer()
                Button(L("quit")) { NSApplication.shared.terminate(nil) }
            }
        }
        .padding(16)
        .frame(width: 440)
        .background(backdrop)
        .environment(\.locale, (Lang(rawValue: lang) ?? .en).locale)
    }

    /// Soft color wash behind the glass; adapts to light and dark mode.
    private var backdrop: some View {
        LinearGradient(colors: [Color.green.opacity(0.10), Color.blue.opacity(0.06), Color.clear],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
            .background(.ultraThinMaterial)
            .ignoresSafeArea()
    }
}

struct HeaderView: View {
    @ObservedObject var tracker: Tracker

    private var ringColor: Color {
        guard let d = tracker.details else { return .gray }
        if tracker.shownLowPower { return .yellow }
        if d.percent < 20 && !d.isCharging { return .red }
        return .green
    }

    var body: some View {
        VStack(spacing: 8) {
            if let d = tracker.details {
                BatteryRing(percent: d.percent, color: ringColor, charging: d.isCharging)
                    .frame(width: 128, height: 128)
                    .padding(.top, 4)
                Text(statusText(d))
                    .font(.callout).foregroundStyle(.secondary)
                    .numericTransition()
                if PowerMode.isSupported { lowPowerPill }
                SinceUnplugView(tracker: tracker)
                if let e = tracker.lowPowerError { Text(e).font(.caption2).foregroundStyle(.red) }
            } else {
                Image(systemName: "powerplug").font(.system(size: 40)).foregroundStyle(.secondary)
                Text(L("no_battery")).font(.headline)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var lowPowerPill: some View {
        let on = tracker.shownLowPower
        return Button { tracker.toggleLowPower() } label: {
            HStack(spacing: 5) {
                Image(systemName: on ? "bolt.badge.checkmark.fill" : "bolt.slash")
                Text("\(L("mode_low")): \(on ? L("on") : L("off"))")
                if tracker.pendingLowPower != nil { ProgressView().controlSize(.mini) }
            }
            .font(.callout.weight(.semibold))
            .padding(.horizontal, 14).padding(.vertical, 6)
            .foregroundStyle(on ? Color.black : Color.primary)
            .glassPill(tint: on ? Color.yellow.opacity(0.9) : nil)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help(L("low_power_help"))
        .animation(.easeInOut(duration: 0.25), value: on)
    }

    private func statusText(_ d: BatteryDetails) -> String {
        switch d.state {
        case .battery:
            if let m = d.timeToEmpty { return L("state_battery") + " · " + L("time_left", Fmt.duration(Double(m) * 60)) }
            return L("state_battery") + " · " + L("calculating")
        case .charging:
            if let m = d.timeToFull { return L("state_charging") + " · " + L("time_to_full", Fmt.duration(Double(m) * 60)) }
            return L("state_charging")
        case .full, .none:
            return L("state_full")
        }
    }
}

struct InfoRow: View {
    let label: String
    let value: String

    init(_ label: String, _ value: String) {
        self.label = label
        self.value = value
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label).foregroundStyle(.secondary)
            Spacer(minLength: 12)
            Text(value).monospacedDigit().multilineTextAlignment(.trailing).textSelection(.enabled)
        }
        .font(.callout)
    }
}

struct SectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.subheadline.weight(.semibold)).padding(.top, 6)
    }
}

/// Launch at login helper.
enum LoginItem {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    static func set(_ on: Bool) throws {
        if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
    }
}

/// "v3.2.4" in the footer: one click checks for an update right away (and installs it).
struct VersionButton: View {
    @ObservedObject private var updater = Updater.shared

    var body: some View {
        Button { Task { await updater.check(installIfFound: true) } } label: {
            HStack(spacing: 4) {
                Text("v\(Updater.currentVersion)")
                switch updater.status {
                case .checking: ProgressView().controlSize(.mini)
                case .installing: Text(L("updating"))
                case .upToDate: Image(systemName: "checkmark.circle").foregroundStyle(.green)
                case .available(let v): Text(L("update_available", v))
                case .failed: Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
                case .idle: EmptyView()
                }
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(updater.status == .checking || updater.status == .installing)
        .help(updaterHelp)
    }

    private var updaterHelp: String {
        switch updater.status {
        case .upToDate: return L("up_to_date")
        case .failed(let m): return m
        default: return L("check_now")
        }
    }
}
