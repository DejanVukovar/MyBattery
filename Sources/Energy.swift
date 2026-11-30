import Darwin
import Foundation

/// Measures how much energy each app uses, from the per-process energy counter macOS keeps
/// (proc_pid_rusage, ri_energy_nj). Only processes of the current user are readable; no root needed.
final class EnergyMonitor: ObservableObject {
    struct AppUsage: Identifiable {
        var id: String { name }
        let name: String
        let watts: Double   // average over the last interval
        let joules: Double  // used on battery since the last unplug
    }

    @Published private(set) var apps: [AppUsage] = []
    @Published private(set) var since: Date?

    private var last: [pid_t: UInt64] = [:]
    private var lastTime: Date?
    private var totals: [String: Double] = [:]
    private var names: [pid_t: String] = [:]
    /// App name → path of its .app bundle (for icons).
    private(set) var bundlePaths: [String: String] = [:]

    /// Energy each app used in the last interval while on battery.
    struct Interval {
        var seconds: Double = 0
        var joules: [String: Double] = [:]
    }

    /// Starts a new "since unplugged" period.
    func reset(at date: Date) {
        totals = [:]
        since = date
    }

    @discardableResult
    func sample(onBattery: Bool, at now: Date) -> Interval {
        let dt = lastTime.map { now.timeIntervalSince($0) } ?? 0
        if dt > 0 && dt < 5 { return Interval() } // the timer and power notifications can fire close together
        var interval = Interval()
        var current: [pid_t: UInt64] = [:]
        var watts: [String: Double] = [:]
        for pid in Self.allPids() {
            guard let e = Self.energy(pid) else { continue }
            current[pid] = e
            guard dt > 0, let e0 = last[pid], e >= e0 else { continue }
            let joules = Double(e - e0) / 1e9
            guard joules > 0 else { continue }
            let name = appName(pid)
            watts[name, default: 0] += joules / dt
            if onBattery {
                totals[name, default: 0] += joules
                interval.joules[name, default: 0] += joules
            }
        }
        names = names.filter { current[$0.key] != nil }
        last = current
        lastTime = now
        guard dt > 0 else { return interval }
        // Long gaps (sleep, app restart) are not attributed to a single interval.
        if onBattery && dt < 600 { interval.seconds = dt } else { interval.joules = [:] }
        let all = Set(watts.keys).union(totals.keys)
        apps = all.map { AppUsage(name: $0, watts: watts[$0] ?? 0, joules: totals[$0] ?? 0) }
            .filter { $0.joules >= 1 || $0.watts >= 0.05 }
            .sorted { ($0.joules, $0.watts) > ($1.joules, $1.watts) }
            .prefix(15).map { $0 }
        return interval
    }

    /// Helper processes are counted under the app bundle they live in.
    private func appName(_ pid: pid_t) -> String {
        if let n = names[pid] { return n }
        var path = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        var name = ""
        if proc_pidpath(pid, &path, UInt32(path.count)) > 0 {
            let p = String(cString: path)
            if let r = p.range(of: ".app/") {
                let bundle = String(p[..<r.lowerBound]) + ".app"
                name = ((bundle as NSString).lastPathComponent as NSString).deletingPathExtension
                if bundlePaths[name] == nil { bundlePaths[name] = bundle }
            }
        }
        if name.isEmpty {
            var buf = [CChar](repeating: 0, count: 256)
            proc_name(pid, &buf, 256)
            name = String(cString: buf)
        }
        if name.isEmpty { name = "pid \(pid)" }
        names[pid] = name
        return name
    }

    private static func energy(_ pid: pid_t) -> UInt64? {
        var info = rusage_info_v6()
        let r = withUnsafeMutablePointer(to: &info) { p in
            p.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V6, $0) }
        }
        return r == 0 ? info.ri_energy_nj : nil
    }

    private static func allPids() -> [pid_t] {
        let n = proc_listallpids(nil, 0)
        guard n > 0 else { return [] }
        var buf = [pid_t](repeating: 0, count: Int(n) + 64)
        let c = proc_listallpids(&buf, Int32(buf.count * MemoryLayout<pid_t>.size))
        return Array(buf.prefix(Int(max(0, c))))
    }
}
