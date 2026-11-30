import SwiftUI

// MARK: - Glass helpers (Liquid Glass on macOS 26+, material fallback before)

extension View {
    /// Rounded glass surface. Uses the system Liquid Glass effect where available.
    @ViewBuilder
    func glassCard(cornerRadius: CGFloat = 14, tint: Color? = nil) -> some View {
        if #available(macOS 26.0, *) {
            // Glass only as a backdrop layer, so the content itself always draws normally.
            self.background {
                ZStack {
                    Color.clear.glassEffect(tint.map { Glass.regular.tint($0.opacity(0.18)) } ?? .regular,
                                            in: .rect(cornerRadius: cornerRadius))
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill((tint ?? Color.secondary).opacity(0.07))
                }
            }
        } else {
            self.background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08)))
        }
    }

    /// Capsule glass surface for pill buttons.
    @ViewBuilder
    func glassPill(tint: Color?) -> some View {
        if #available(macOS 26.0, *) {
            self.background {
                ZStack {
                    Color.clear.glassEffect(tint.map { Glass.regular.tint($0) } ?? .regular, in: .capsule)
                    // Visible even where glass can't draw (e.g. reduced transparency).
                    Capsule().fill((tint ?? Color.secondary).opacity(tint == nil ? 0.10 : 0.55))
                }
            }
        } else {
            self.background(Capsule().fill(tint ?? Color.secondary.opacity(0.18)))
        }
    }

    /// Animated number changes (macOS 14+).
    @ViewBuilder
    func numericTransition() -> some View {
        if #available(macOS 14.0, *) { self.contentTransition(.numericText()) } else { self }
    }
}

// MARK: - Battery ring

struct BatteryRing: View {
    let percent: Int
    let color: Color
    let charging: Bool

    var body: some View {
        ZStack {
            Circle()
                .stroke(color.opacity(0.18), lineWidth: 12)
            Circle()
                .trim(from: 0, to: CGFloat(max(0, min(100, percent))) / 100)
                .stroke(AngularGradient(colors: [color.opacity(0.65), color], center: .center,
                                        startAngle: .degrees(0), endAngle: .degrees(360 * Double(percent) / 100)),
                        style: StrokeStyle(lineWidth: 12, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: color.opacity(0.35), radius: 6)
            VStack(spacing: 0) {
                if charging {
                    Image(systemName: "bolt.fill").font(.system(size: 13, weight: .bold)).foregroundStyle(color)
                }
                Text("\(percent)%")
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .numericTransition()
            }
        }
        .animation(.easeOut(duration: 0.6), value: percent)
        .animation(.easeInOut(duration: 0.4), value: color)
    }
}

// MARK: - Stat card

struct StatCard: View {
    let icon: String
    let color: Color
    let title: String
    let value: String
    var caption: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 20, height: 20)
                    .background(Circle().fill(color.gradient))
                Text(title).font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
            }
            Text(value)
                .font(.system(size: 19, weight: .semibold, design: .rounded))
                .lineLimit(1).minimumScaleFactor(0.7)
                .numericTransition()
            Text(caption.isEmpty ? " " : caption)
                .font(.caption2).foregroundStyle(.secondary).lineLimit(2)
        }
        .padding(10)
        .frame(maxWidth: .infinity, minHeight: 86, alignment: .topLeading)
        .glassCard(cornerRadius: 14, tint: color)
        .animation(.easeInOut(duration: 0.3), value: value)
    }
}

/// Accent colors used across the app.
enum Accent {
    static let health = Color.green
    static let cycles = Color.blue
    static let temperature = Color(red: 1.0, green: 0.45, blue: 0.38) // coral
    static let power = Color.purple
    static let time = Color.orange
    static let discharge = Color.teal
}
