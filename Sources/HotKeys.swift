import AppKit
import Carbon.HIToolbox

/// Global keyboard shortcuts (⌃⌥ + letter) via Carbon hot keys, so no Accessibility permission is needed.
final class HotKeys {
    static let shared = HotKeys()
    static let letters: [String: Int] = [
        "A": kVK_ANSI_A, "B": kVK_ANSI_B, "C": kVK_ANSI_C, "D": kVK_ANSI_D, "E": kVK_ANSI_E, "F": kVK_ANSI_F,
        "G": kVK_ANSI_G, "H": kVK_ANSI_H, "I": kVK_ANSI_I, "J": kVK_ANSI_J, "K": kVK_ANSI_K, "L": kVK_ANSI_L,
        "M": kVK_ANSI_M, "N": kVK_ANSI_N, "O": kVK_ANSI_O, "P": kVK_ANSI_P, "Q": kVK_ANSI_Q, "R": kVK_ANSI_R,
        "S": kVK_ANSI_S, "T": kVK_ANSI_T, "U": kVK_ANSI_U, "V": kVK_ANSI_V, "W": kVK_ANSI_W, "X": kVK_ANSI_X,
        "Y": kVK_ANSI_Y, "Z": kVK_ANSI_Z,
    ]

    var onLowPower: (() -> Void)?
    private var refs: [EventHotKeyRef] = []
    private var handlerInstalled = false

    /// (Re)registers the shortcuts from the current settings.
    func register() {
        for r in refs { UnregisterEventHotKey(r) }
        refs = []
        installHandler()
        let d = UserDefaults.standard
        if Settings.bool(Settings.hotkeyOpen, default: true) {
            add(id: 1, letter: d.string(forKey: Settings.hotkeyOpenKey) ?? "B")
        }
        if Settings.bool(Settings.hotkeyLowPower, default: true) {
            add(id: 2, letter: d.string(forKey: Settings.hotkeyLowPowerKey) ?? "L")
        }
    }

    private func add(id: UInt32, letter: String) {
        guard let code = Self.letters[letter] else { return }
        var ref: EventHotKeyRef?
        let hkID = EventHotKeyID(signature: OSType(0x4D594254), id: id) // 'MYBT'
        if RegisterEventHotKey(UInt32(code), UInt32(controlKey | optionKey), hkID,
                               GetApplicationEventTarget(), 0, &ref) == noErr, let ref {
            refs.append(ref)
        }
    }

    private func installHandler() {
        guard !handlerInstalled else { return }
        handlerInstalled = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            let which = id.id
            DispatchQueue.main.async { HotKeys.shared.fire(which) }
            return noErr
        }, 1, &spec, nil, nil)
    }

    private func fire(_ id: UInt32) {
        switch id {
        case 1: Self.togglePopover()
        case 2: onLowPower?()
        default: break
        }
    }

    /// Clicks the app's own menu bar item, which opens or closes the popover.
    static func togglePopover() {
        NSApp.activate(ignoringOtherApps: true)
        for w in NSApp.windows {
            if let b = findStatusButton(w.contentView) { b.performClick(nil); return }
        }
    }

    private static func findStatusButton(_ v: NSView?) -> NSButton? {
        guard let v else { return nil }
        if String(describing: type(of: v)).contains("StatusBarButton"), let b = v as? NSButton { return b }
        for s in v.subviews { if let b = findStatusButton(s) { return b } }
        return nil
    }
}
