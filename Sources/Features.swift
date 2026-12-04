import AppKit
import Charts
import SwiftUI

// MARK: - Charging habits

struct HabitScore {
    let score: Int
    let fullShare: Double   // share of plugged-in time spent at ≥ 95 %
    let lowDrops: Int       // battery sessions that ended below 20 %
    let deepDrops: Int      // … below 10 %
    let hotShare: Double    // share of plugged-in time at ≥ 35 °C
    var tips: [String] {
        var t: [String] = []
        if fullShare > 0.3 { t.append(L("tip_full")) }
        if deepDrops > 0 { t.append(L("tip_deep")) } else if lowDrops > 2 { t.append(L("tip_low")) }
        if hotShare > 0.1 { t.append(L("tip_hot")) }
        return t.isEmpty ? [L("tip_good")] : t
    }
}

// MARK: - Records

struct BatteryRecords {
    var longestSession: Session?
    var mostDay: (date: Date, seconds: Double)?
    var bestRuntime: (month: Date, seconds: Double)?
    var lowestDrain: (month: Date, rate: Double)?
    var longestSleep: SleepEvent?
}

extension Tracker {
    private var last30: [(date: Date, stats: DayStats)] {
        let cutoff = Calendar.current.date(byAdding: .day, value: -30, to: Calendar.current.startOfDay(for: Date())) ?? Date()
        return dayList.filter { $0.date >= cutoff }
    }

    var habitScore: HabitScore? {
        let days = last30
        guard days.count >= 3 else { return nil }
        let plugged = days.reduce(0) { $0 + $1.stats.chargingSeconds + $1.stats.fullSeconds }
        let high = days.reduce(0) { $0 + $1.stats.highPluggedSeconds }
        let hot = days.reduce(0) { $0 + $1.stats.hotChargeSeconds }
        let cutoff = days.first?.date ?? Date()
        let sessions = store.sessions.filter { $0.start >= cutoff && !$0.isOpen }
        let low = sessions.filter { $0.endPercent < 20 }.count
        let deep = sessions.filter { $0.endPercent < 10 }.count
        let fullShare = plugged > 0 ? min(1, high / plugged) : 0
        let hotShare = plugged > 0 ? min(1, hot / plugged) : 0
        var score = 100.0
        score -= fullShare * 40
        score -= min(25, Double(deep) * 8)
        score -= min(15, Double(max(0, low - deep)) * 3)
        score -= min(20, hotShare * 40)
        return HabitScore(score: Int(max(0, score).rounded()), fullShare: fullShare,
                          lowDrops: low, deepDrops: deep, hotShare: hotShare)
    }

    var records: BatteryRecords {
        var r = BatteryRecords()
        r.longestSession = store.sessions.max { $0.duration < $1.duration }
        if let m = dayList.max(by: { $0.stats.batterySeconds < $1.stats.batterySeconds }), m.stats.batterySeconds > 0 {
            r.mostDay = (m.date, m.stats.batterySeconds)
        }
        let months = monthlyRuntime
        if let b = months.max(by: { ($0.estimate.fullChargeSeconds ?? 0) < ($1.estimate.fullChargeSeconds ?? 0) }),
           let s = b.estimate.fullChargeSeconds { r.bestRuntime = (b.month, s) }
        if let l = months.min(by: { ($0.estimate.percentPerHour ?? .infinity) < ($1.estimate.percentPerHour ?? .infinity) }),
           let rate = l.estimate.percentPerHour { r.lowestDrain = (l.month, rate) }
        r.longestSleep = store.sleeps.max { $0.wake.timeIntervalSince($0.sleep) < $1.wake.timeIntervalSince($1.sleep) }
        return r
    }

    // MARK: Health forecast

    /// Date when health (full charge ÷ design capacity) reaches 80 %, from a linear trend.
    /// Needs ≥ 14 days between the first and last snapshot and a measurable decline.
    var health80Date: Date? {
        let pts: [(x: Double, y: Double)] = dayList.compactMap { e in
            guard let m = e.stats.maxCapacity, let d = e.stats.designCapacity, d > 0 else { return nil }
            return (e.date.timeIntervalSince1970 / 86400, Double(m) / Double(d) * 100)
        }
        guard pts.count >= 5, let f = pts.first, let l = pts.last, l.x - f.x >= 14 else { return nil }
        let n = Double(pts.count)
        let mx = pts.reduce(0) { $0 + $1.x } / n, my = pts.reduce(0) { $0 + $1.y } / n
        let sxx = pts.reduce(0) { $0 + ($1.x - mx) * ($1.x - mx) }
        guard sxx > 0 else { return nil }
        let slope = pts.reduce(0) { $0 + ($1.x - mx) * ($1.y - my) } / sxx // % per day
        guard slope < -0.0005 else { return nil }
        let now = details?.healthPercent ?? (my + slope * (Date().timeIntervalSince1970 / 86400 - mx))
        if now <= 80 { return Date() }
        return Date().addingTimeInterval((now - 80) / -slope * 86400)
    }

    var health80Text: String {
        guard let d = health80Date else { return L("health_collecting") }
        let days = d.timeIntervalSinceNow / 86400
        if days < 1 { return Fmt.month(d) }
        return L("eta_value", L("years", Fmt.number(days / 365, digits: 1)), Fmt.month(d))
    }

    // MARK: Monthly PDF report

    @MainActor
    func pdfReport(for month: Date) -> Data? {
        let view = MonthReportView(tracker: self, month: month)
            .frame(width: 595)
            .environment(\.colorScheme, .light)
            .environment(\.locale, L10n.current.locale)
        let renderer = ImageRenderer(content: view)
        let data = NSMutableData()
        renderer.render { size, draw in
            var box = CGRect(origin: .zero, size: size)
            guard let consumer = CGDataConsumer(data: data as CFMutableData),
                  let ctx = CGContext(consumer: consumer, mediaBox: &box, nil) else { return }
            ctx.beginPDFPage(nil)
            draw(ctx)
            ctx.endPDFPage()
            ctx.closePDF()
        }
        return data.length > 0 ? data as Data : nil
    }

    static func reportFileName(_ month: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM"
        return "My Battery \(f.string(from: month)).pdf"
    }

    /// Save panel for this month's report.
    @MainActor
    func savePDFWithPanel() -> URL? {
        let month = Calendar.current.dateInterval(of: .month, for: Date())?.start ?? Date()
        let panel = NSSavePanel()
        panel.nameFieldStringValue = Self.reportFileName(month)
        panel.allowedContentTypes = [.pdf]
        panel.canCreateDirectories = true
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url, let data = pdfReport(for: month) else { return nil }
        try? data.write(to: url, options: .atomic)
        NSWorkspace.shared.activateFileViewerSelecting([url])
        return url
    }

    /// On the first tick of a new month, saves last month's report (if enabled).
    func monthlyPDFIfDue() {
        guard Settings.bool(Settings.pdfAuto, default: false) else { return }
        let cal = Calendar.current
        guard let thisMonth = cal.dateInterval(of: .month, for: Date())?.start else { return }
        let key = DayKey.of(thisMonth)
        let defaults = UserDefaults.standard
        guard let last = defaults.string(forKey: Settings.lastPdfMonth) else {
            defaults.set(key, forKey: Settings.lastPdfMonth) // start counting from now
            return
        }
        guard last != key, let prev = cal.date(byAdding: .month, value: -1, to: thisMonth) else { return }
        defaults.set(key, forKey: Settings.lastPdfMonth)
        Task { @MainActor in
            guard let data = self.pdfReport(for: prev) else { return }
            let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            let dir = docs.appendingPathComponent("My Battery Reports", isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try? data.write(to: dir.appendingPathComponent(Self.reportFileName(prev)), options: .atomic)
        }
    }
}

// MARK: - Views

struct HabitsView: View {
    @ObservedObject var tracker: Tracker

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionTitle(L("habits_title"))
            Text(L("habits_hint")).font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if let h = tracker.habitScore {
                HStack(spacing: 14) {
                    ScoreRing(score: h.score).frame(width: 74, height: 74)
                    VStack(alignment: .leading, spacing: 3) {
                        InfoRow(L("at_full_share"), Fmt.percent(h.fullShare * 100))
                        InfoRow(L("low_drops"), "\(h.lowDrops)")
                        InfoRow(L("deep_discharges"), "\(h.deepDrops)")
                        InfoRow(L("hot_charging"), Fmt.percent(h.hotShare * 100))
                    }
                }
                ForEach(h.tips, id: \.self) { tip in
                    Label(tip, systemImage: "lightbulb.fill")
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Text(L("habits_collecting")).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

struct ScoreRing: View {
    let score: Int
    private var color: Color { score >= 80 ? .green : (score >= 60 ? .yellow : .red) }
    var body: some View {
        ZStack {
            Circle().stroke(color.opacity(0.18), lineWidth: 8)
            Circle().trim(from: 0, to: CGFloat(score) / 100)
                .stroke(color, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(score)").font(.system(size: 22, weight: .bold, design: .rounded)).numericTransition()
        }
        .animation(.easeOut(duration: 0.6), value: score)
    }
}

struct RecordsView: View {
    @ObservedObject var tracker: Tracker

    var body: some View {
        let r = tracker.records
        VStack(alignment: .leading, spacing: 6) {
            SectionTitle(L("records_title"))
            if let s = r.longestSession {
                InfoRow(L("rec_longest_session"), "\(Fmt.duration(s.duration)) · \(Fmt.day(s.start))")
            }
            if let m = r.mostDay { InfoRow(L("rec_most_day"), "\(Fmt.duration(m.seconds)) · \(Fmt.day(m.date))") }
            if let b = r.bestRuntime { InfoRow(L("rec_best_runtime"), "\(Fmt.duration(b.seconds)) · \(Fmt.month(b.month))") }
            if let l = r.lowestDrain {
                InfoRow(L("rec_lowest_drain"), "\(Fmt.number(l.rate, digits: 1)) %/h · \(Fmt.month(l.month))")
            }
            if let s = r.longestSleep {
                InfoRow(L("rec_longest_sleep"), "\(Fmt.duration(s.wake.timeIntervalSince(s.sleep))) · \(Fmt.day(s.sleep))")
            }
        }
    }
}

private struct ReportDay: Identifiable {
    let id = UUID()
    let day: Date
    let hours: Double
}

/// One-page monthly report rendered to PDF (plain backgrounds so it prints well).
struct MonthReportView: View {
    let tracker: Tracker
    let month: Date

    var body: some View {
        let cal = Calendar.current
        let interval = cal.dateInterval(of: .month, for: month)!
        let days = tracker.dayList.filter { interval.contains($0.date) }
        let stats = days.map(\.stats)
        let runtime = RuntimeEstimate(stats)
        let lp = LowPowerSavings(stats, baselineRate: tracker.normalDrainRate)
        let d = tracker.details
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(nsImage: NSApplication.shared.applicationIconImage).resizable().frame(width: 44, height: 44)
                VStack(alignment: .leading) {
                    Text("\(SystemInfo.appName) · \(L("report_title"))").font(.title2.bold())
                    Text(Fmt.month(month)).font(.title3).foregroundStyle(.secondary)
                }
                Spacer()
                Text(L("report_created", Fmt.fullDate(Date()))).font(.caption).foregroundStyle(.secondary)
            }
            Divider()
            Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 6) {
                row(L("total_battery_time"), Fmt.duration(stats.reduce(0) { $0 + $1.batterySeconds }))
                row(L("asleep"), Fmt.duration(stats.reduce(0) { $0 + $1.sleepSeconds }))
                row(L("discharge_cycles"), Fmt.number(stats.reduce(0) { $0 + $1.drainedPercent } / 100, digits: 1))
                row(L("charged"), "\(Int(stats.reduce(0) { $0 + $1.chargedPercent }))%")
                row(L("total_charges"), "\(stats.reduce(0) { $0 + $1.chargeCount })")
                row(L("full_charge_runtime"), runtime.fullChargeSeconds.map { Fmt.duration($0) } ?? "–")
                row(L("drain_rate"), runtime.percentPerHour.map { Fmt.number($0, digits: 1) + " %/h" } ?? "–")
                row(L("lp_savings"), lp.hasData ? "+" + Fmt.duration(lp.extraSeconds) : "–")
                row(L("health"), d?.healthPercent.map { Fmt.percent($0, digits: 1) } ?? "–")
                row(L("charge_cycles"), d?.cycleCount.map { L("of", "\($0)", "\(d!.designCycleCount)") } ?? "–")
                row(L("cycles_eta_title", "\(d?.designCycleCount ?? 1000)"), tracker.cycleEstimateText ?? "–")
                row(L("health80_title"), tracker.health80Date.map { _ in tracker.health80Text } ?? "–")
                row(L("habits_title"), tracker.habitScore.map { "\($0.score) / 100" } ?? "–")
            }
            .font(.callout)
            let apps = monthApps(interval)
            if !apps.isEmpty {
                Text(L("top_apps")).font(.headline).padding(.top, 6)
                Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 4) {
                    ForEach(apps.prefix(10)) { a in
                        GridRow {
                            Text(a.name).lineLimit(1)
                            Text(Fmt.number(a.wh, digits: 2) + " Wh").monospacedDigit()
                            Text(Fmt.duration(a.seconds)).monospacedDigit().foregroundStyle(.secondary)
                        }
                    }
                }
                .font(.callout)
            }
            Text(L("report_daily")).font(.headline).padding(.top, 6)
            Chart(days.map { ReportDay(day: $0.date, hours: $0.stats.batterySeconds / 3600) }) { p in
                BarMark(x: .value("day", p.day, unit: .day), y: .value(L("hours"), p.hours))
                    .cornerRadius(3)
                    .foregroundStyle(.linearGradient(colors: [.green, .green.opacity(0.5)], startPoint: .top, endPoint: .bottom))
            }
            .chartXScale(domain: interval.start...interval.end)
            .chartXAxis {
                AxisMarks(values: .stride(by: .day, count: 5)) { _ in
                    AxisGridLine(); AxisValueLabel(format: .dateTime.day())
                }
            }
            .chartYAxisLabel(L("hours"))
            .frame(height: 170)
            Text("© \(SystemInfo.author) · \(SystemInfo.email)").font(.caption2).foregroundStyle(.secondary)
        }
        .padding(36)
        .background(Color.white)
        .foregroundStyle(Color.black)
    }

    private func monthApps(_ interval: DateInterval) -> [AppTotal] {
        let first = DayKey.of(interval.start), last = DayKey.of(interval.end.addingTimeInterval(-1))
        var j: [String: Double] = [:], s: [String: Double] = [:]
        for (day, apps) in tracker.store.appEnergy where day >= first && day <= last {
            for (name, u) in apps { j[name, default: 0] += u.j; s[name, default: 0] += u.s }
        }
        return j.map { AppTotal(name: $0.key, joules: $0.value, seconds: s[$0.key] ?? 0) }
            .filter { $0.joules >= 1 }.sorted { $0.joules > $1.joules }
    }

    private func row(_ k: String, _ v: String) -> some View {
        GridRow {
            Text(k).foregroundStyle(.secondary)
            Text(v).monospacedDigit()
        }
    }
}
