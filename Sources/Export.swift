import AppKit
import Foundation

extension Tracker {
    /// Writes the collected data as CSV files (UTF-8, comma-separated, dot decimals) into a new folder.
    func exportCSV(to folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]
        func n(_ v: Double, _ digits: Int = 1) -> String { String(format: "%.\(digits)f", v) }
        func m(_ seconds: Double) -> String { n(seconds / 60) }
        func q(_ s: String) -> String { "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
        func write(_ name: String, _ header: [String], _ rows: [[String]]) throws {
            let text = ([header] + rows).map { $0.joined(separator: ",") }.joined(separator: "\r\n") + "\r\n"
            try ("\u{FEFF}" + text).data(using: .utf8)!.write(to: folder.appendingPathComponent(name), options: .atomic)
        }

        try write("daily.csv",
                  ["date", "battery_min", "awake_min", "sleep_min", "charging_min", "plugged_full_min",
                   "drained_pct", "sleep_drained_pct", "charged_pct", "charges", "cycle_count",
                   "full_capacity_mah", "design_capacity_mah"],
                  store.days.keys.sorted().map { key in
                      let s = store.days[key]!
                      return [key, m(s.batterySeconds), m(max(0, s.batterySeconds - s.sleepSeconds)), m(s.sleepSeconds),
                              m(s.chargingSeconds), m(s.fullSeconds), n(s.drainedPercent, 0), n(s.sleepDrainedPercent, 0),
                              n(s.chargedPercent, 0), "\(s.chargeCount)", s.cycleCount.map { "\($0)" } ?? "",
                              s.maxCapacity.map { "\($0)" } ?? "", s.designCapacity.map { "\($0)" } ?? ""]
                  })

        try write("sessions.csv", ["start", "end", "duration_min", "start_pct", "end_pct", "drained_pct"],
                  store.sessions.map { s in
                      [iso.string(from: s.start), iso.string(from: s.end), m(s.duration),
                       "\(s.startPercent)", "\(s.endPercent)", n(s.drainedPercent, 0)]
                  })

        try write("samples.csv", ["time", "percent", "watts"],
                  store.samples.map { [iso.string(from: $0.t), "\($0.percent)", n($0.watts, 2)] })

        try write("app_energy.csv", ["date", "app", "wh", "active_min"],
                  store.appEnergy.keys.sorted().flatMap { day in
                      store.appEnergy[day]!.sorted { $0.value.j > $1.value.j }.map { app, u in
                          [day, q(app), n(u.j / 3600, 3), m(u.s)]
                      }
                  })

        try write("sleep.csv", ["sleep", "wake", "duration_min", "on_battery", "drained_pct"],
                  store.sleeps.map { e in
                      [iso.string(from: e.sleep), iso.string(from: e.wake), m(e.wake.timeIntervalSince(e.sleep)),
                       e.onBattery ? "1" : "0", "\(e.drained)"]
                  })

        func runtimeRow(_ label: String, _ e: RuntimeEstimate) -> [String] {
            [q(label), m(e.awakeSeconds), n(e.drained, 0),
             e.fullChargeSeconds.map { n($0 / 3600, 2) } ?? "", e.percentPerHour.map { n($0, 2) } ?? ""]
        }
        var runtimeRows = [runtimeRow("last 7 days", runtime(lastDays: 7)),
                           runtimeRow("last 30 days", runtime(lastDays: 30)),
                           runtimeRow("all time", runtimeAllTime)]
        let monthFormat = DateFormatter()
        monthFormat.dateFormat = "yyyy-MM"
        runtimeRows += monthlyRuntime.map { runtimeRow(monthFormat.string(from: $0.month), $0.estimate) }
        try write("runtime_report.csv",
                  ["period", "awake_on_battery_min", "drained_awake_pct", "full_charge_hours", "drain_pct_per_hour"],
                  runtimeRows)
    }

    /// Shows a Save panel and exports. Returns the folder, or nil if cancelled.
    @discardableResult
    func exportWithPanel() throws -> URL? {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "My Battery \(DayKey.of(Date()))"
        panel.canCreateDirectories = true
        panel.title = L("export_csv")
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        try exportCSV(to: url)
        NSWorkspace.shared.activateFileViewerSelecting([url])
        return url
    }
}
