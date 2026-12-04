import Charts
import SwiftUI

private struct LevelPoint: Identifiable {
    let id = UUID()
    let t: Date
    let percent: Int
}

/// Details of the battery session in progress (or the last finished one when plugged in).
struct SessionDetailView: View {
    @ObservedObject var tracker: Tracker

    var body: some View {
        let picked = tracker.detailSessionID.flatMap { id in tracker.store.sessions.first { $0.id == id } }
        let live = picked.map { $0.isOpen ? tracker.openSession : nil } ?? tracker.openSession
        if let s = live ?? picked ?? tracker.lastClosedSession {
            TimelineView(.periodic(from: .now, by: 30)) { ctx in
                content(s, live: live != nil, now: ctx.date)
            }
        } else {
            back
            Text(L("sess_no_data")).font(.callout).foregroundStyle(.secondary)
        }
    }

    private func breakdown(_ title: String, _ seconds: Double) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.subheadline.weight(.medium)).foregroundStyle(Color.primary.opacity(0.72))
                .lineLimit(1).minimumScaleFactor(0.85)
            Text(Fmt.duration(seconds)).font(.title3.weight(.semibold)).monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var back: some View {
        Button { tracker.showSessionDetail = false; tracker.detailSessionID = nil } label: {
            Label(L("back"), systemImage: "chevron.left").font(.callout.weight(.medium))
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.accentColor)
    }

    @ViewBuilder
    private func content(_ s: Session, live: Bool, now: Date) -> some View {
        let current = live ? (tracker.details?.percent ?? s.endPercent) : s.endPercent
        let awake = live ? s.elapsed(at: now) : s.awakeSeconds
        let total = live ? s.total(at: now) : s.totalSeconds
        let used = Double(max(0, s.startPercent - current))
        let rate: Double? = (awake >= 600 && used >= 2) ? used / (awake / 3600) : nil
        let end = live ? now : s.end
        let points = tracker.store.samples
            .filter { $0.t >= s.start && $0.t <= end }
            .map { LevelPoint(t: $0.t, percent: $0.percent) }

        VStack(alignment: .leading, spacing: 10) {
            back

            HStack(spacing: 10) {
                breakdown(L("sess_awake"), awake)
                breakdown(L("sess_off"), max(0, total - awake))
                breakdown(L("sess_total"), total)
            }

            // 1. Level over the session
            SectionTitle(L("sess_level"))
            if points.count >= 2 {
                Chart(points) { p in
                    AreaMark(x: .value("t", p.t), y: .value("%", p.percent))
                        .interpolationMethod(.catmullRom)
                        .foregroundStyle(.linearGradient(colors: [.green.opacity(0.4), .green.opacity(0.02)],
                                                         startPoint: .top, endPoint: .bottom))
                    LineMark(x: .value("t", p.t), y: .value("%", p.percent))
                        .interpolationMethod(.catmullRom)
                        .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        .foregroundStyle(.green)
                }
                .chartYScale(domain: 0...100)
                .frame(height: 120)
            } else {
                Text(L("sess_no_data")).font(.caption).foregroundStyle(.secondary)
            }

            // 2–3. Average and pace
            HStack(spacing: 8) {
                StatCard(icon: "bolt.fill", color: Accent.power, title: L("sess_average"),
                         value: s.averageWatts.map { Fmt.number($0, digits: 1) + " W" } ?? "–",
                         caption: rate.map { Fmt.number($0, digits: 1) + " %/h" } ?? "")
                StatCard(icon: "gauge.with.dots.needle.67percent", color: .green, title: L("sess_full_pace"),
                         value: rate.map { Fmt.duration(100 / $0 * 3600) } ?? "–",
                         caption: live ? (rate.map { L("sess_left_pace") + ": " + Fmt.duration(Double(current) / $0 * 3600) } ?? "") : "")
            }

            // 4. Top apps
            let apps = s.appJ.sorted { $0.value > $1.value }.prefix(3)
            if !apps.isEmpty {
                SectionTitle(L("sess_top_apps"))
                ForEach(Array(apps), id: \.key) { name, j in
                    HStack(spacing: 8) {
                        AppIcon(path: tracker.store.appPaths[name]).frame(width: 20, height: 20)
                        Text(name).lineLimit(1)
                        Spacer()
                        Text(Fmt.number(j / 3600, digits: 2) + " Wh").monospacedDigit().foregroundStyle(.secondary)
                    }
                    .font(.callout)
                }
            }

            // 5. Low Power
            if s.lowPowerSeconds >= 60 {
                SectionTitle(L("sess_lp"))
                let saved: Double? = tracker.normalDrainRate.map { base in
                    let pct = max(0, s.lowPowerSeconds / 3600 * base - s.lowPowerDrained)
                    return pct / base * 3600
                }
                InfoRow(L("lp_time"), Fmt.duration(s.lowPowerSeconds)
                        + (saved.map { " · " + L("sess_saved", Fmt.duration($0)) } ?? ""))
            }

            // 6. Recent finished sessions
            let recent = tracker.store.sessions.filter { !$0.isOpen && $0.duration >= 60 }.suffix(10).reversed()
            if !recent.isEmpty {
                SectionTitle(L("sess_recent"))
                ForEach(Array(recent)) { r in
                    Button { tracker.openSessionDetail(r) } label: { HStack {
                        Text(sessionSpan(r)).lineLimit(1).minimumScaleFactor(0.8)
                        Spacer()
                        Text(Fmt.duration(r.awakeSeconds))
                            .help("\(L("sess_awake")) \(Fmt.duration(r.awakeSeconds)) · \(L("sess_off")) \(Fmt.duration(r.offSeconds)) · \(L("sess_total")) \(Fmt.duration(r.totalSeconds))")
                        Text("/ " + Fmt.duration(r.totalSeconds)).font(.caption).foregroundStyle(.secondary)
                        Text("\(r.startPercent)→\(r.endPercent)%").frame(width: 70, alignment: .trailing)
                        Text(r.averageWatts.map { Fmt.number($0, digits: 1) + " W" } ?? "–")
                            .foregroundStyle(.secondary).frame(width: 52, alignment: .trailing)
                    }
                    .font(.callout.monospacedDigit())
                    .contentShape(Rectangle()) }
                    .buttonStyle(.plain)
                    .foregroundStyle(r.id == s.id ? Color.accentColor : Color.primary)
                }
            }
        }
    }
}
