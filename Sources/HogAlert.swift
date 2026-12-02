import AppKit
import UserNotifications

/// Warns when a single app uses a lot of energy on battery.
/// Thresholds: average above X W over 5 minutes, or more than Y % of a full charge in 30 minutes.
/// One alert per app per hour; apps on the ignore list are skipped.
final class HogAlert: NSObject, UNUserNotificationCenterDelegate {
    static let shared = HogAlert()
    static let category = "APP_HOG"

    private var window: [(time: Date, seconds: Double, joules: [String: Double])] = []
    private var lastAlert: [String: Date] = [:]
    private var paths: [String: String] = [:]

    func setUp() {
        let center = UNUserNotificationCenter.current()
        let quit = UNNotificationAction(identifier: "QUIT", title: L("hog_quit"), options: [.destructive])
        let ignore = UNNotificationAction(identifier: "IGNORE", title: L("hog_ignore"), options: [])
        center.setNotificationCategories([UNNotificationCategory(identifier: Self.category, actions: [quit, ignore],
                                                                 intentIdentifiers: [], options: [])])
        center.delegate = self
    }

    static var ignored: [String] {
        get { UserDefaults.standard.stringArray(forKey: Settings.hogIgnored) ?? [] }
        set { UserDefaults.standard.set(newValue.sorted(), forKey: Settings.hogIgnored) }
    }

    /// Feed one measured interval on battery. `fullWh` = energy of a full charge.
    func add(_ interval: EnergyMonitor.Interval, paths: [String: String], fullWh: Double?, notify: (String, String, [String: String]) -> Void) {
        let now = Date()
        self.paths.merge(paths) { a, _ in a }
        window.append((now, interval.seconds, interval.joules))
        window.removeAll { now.timeIntervalSince($0.time) > 1800 }
        guard Settings.bool(Settings.notifyAppHog, default: false) else { return }

        let limitW = UserDefaults.standard.object(forKey: Settings.hogWatts) as? Double ?? 5
        let limitPct = UserDefaults.standard.object(forKey: Settings.hogPercent) as? Double ?? 5
        let recent = window.filter { now.timeIntervalSince($0.time) <= 300 }
        let recentSecs = recent.reduce(0) { $0 + $1.seconds }
        let ignored = Set(Self.ignored)

        for name in interval.joules.keys where !ignored.contains(name) {
            if let last = lastAlert[name], now.timeIntervalSince(last) < 3600 { continue }
            let j5 = recent.reduce(0) { $0 + ($1.joules[name] ?? 0) }
            let watts = recentSecs >= 240 ? j5 / recentSecs : 0
            let j30 = window.reduce(0) { $0 + ($1.joules[name] ?? 0) }
            let pct = fullWh.map { $0 > 0 ? j30 / 3600 / $0 * 100 : 0 } ?? 0
            guard watts >= limitW || pct >= limitPct else { continue }
            lastAlert[name] = now
            notify(L("hog_title", name),
                   L("hog_body", Fmt.number(watts, digits: 1) + " W", Fmt.percent(pct, digits: 1)),
                   ["app": name, "path": self.paths[name] ?? ""])
        }
    }

    // MARK: Notification actions

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler done: @escaping () -> Void) {
        let info = response.notification.request.content.userInfo
        let name = info["app"] as? String ?? ""
        let path = info["path"] as? String ?? ""
        DispatchQueue.main.async {
            switch response.actionIdentifier {
            case "QUIT":
                for app in NSWorkspace.shared.runningApplications
                where (!path.isEmpty && app.bundleURL?.path == path) || (path.isEmpty && app.localizedName == name) {
                    app.terminate()
                }
            case "IGNORE":
                if !name.isEmpty, !Self.ignored.contains(name) { Self.ignored.append(name) }
            default:
                if info["open"] as? String == "popover" { HotKeys.togglePopover() }
            }
            done()
        }
    }

    /// Show notifications even while My Battery's popover is open.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
        done([.banner, .sound])
    }
}
