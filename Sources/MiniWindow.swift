import AppKit
import SwiftUI

/// Optional small always-on-top window with the battery level and today's time on battery.
final class MiniWindow: NSObject, NSWindowDelegate {
    static let shared = MiniWindow()
    private var panel: NSPanel?
    private weak var tracker: Tracker?

    func attach(_ tracker: Tracker) {
        self.tracker = tracker
        if Settings.bool(Settings.miniWindow, default: false) { show() }
    }

    func setVisible(_ on: Bool) { on ? show() : hide() }

    private func show() {
        guard let tracker else { return }
        if panel == nil {
            let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 170, height: 64),
                            styleMask: [.titled, .closable, .utilityWindow, .nonactivatingPanel, .fullSizeContentView],
                            backing: .buffered, defer: false)
            p.titleVisibility = .hidden
            p.titlebarAppearsTransparent = true
            p.isMovableByWindowBackground = true
            p.level = .floating
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            p.hidesOnDeactivate = false
            p.isReleasedWhenClosed = false
            p.delegate = self
            p.contentView = NSHostingView(rootView: MiniView(tracker: tracker))
            if !p.setFrameUsingName("MyBatteryMini") {
                if let s = NSScreen.main?.visibleFrame {
                    p.setFrameOrigin(NSPoint(x: s.maxX - 190, y: s.maxY - 90))
                }
            }
            p.setFrameAutosaveName("MyBatteryMini")
            panel = p
        }
        panel?.orderFrontRegardless()
    }

    private func hide() { panel?.orderOut(nil) }

    func windowWillClose(_ notification: Notification) {
        UserDefaults.standard.set(false, forKey: Settings.miniWindow)
    }
}

struct MiniView: View {
    @ObservedObject var tracker: Tracker

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: batterySymbol(tracker.details))
                .font(.system(size: 22))
                .foregroundStyle(tracker.details?.isCharging == true ? .green : .primary)
            VStack(alignment: .leading, spacing: 0) {
                Text(tracker.details.map { "\($0.percent)%" } ?? "–")
                    .font(.system(size: 20, weight: .semibold, design: .rounded))
                Text("\(L("today")): \(Fmt.duration(tracker.today.batterySeconds))")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.top, 14)
        .padding(.bottom, 8)
        .frame(width: 170, height: 64)
    }
}
