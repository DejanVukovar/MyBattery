import Foundation
import ServiceManagement

/// One-time move from the old identifier (com.dejan.mojabaterija, data folder "MojaBaterija")
/// to io.github.mybattery and the "MyBattery" data folder. The old files are kept as a backup.
enum Migration {
    static let legacyDomain = "com.dejan.mojabaterija"
    static let legacyFolder = "MojaBaterija"
    static let folder = "MyBattery"
    private static let doneKey = "migratedFromLegacy"

    static var dataDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(folder, isDirectory: true)
    }

    static func run() {
        let d = UserDefaults.standard
        guard !d.bool(forKey: doneKey) else { return }

        // Settings: copy every key the new domain doesn't have yet.
        if let old = d.persistentDomain(forName: legacyDomain) {
            for (k, v) in old where d.object(forKey: k) == nil { d.set(v, forKey: k) }
        }

        // Data: copy the old folder if the new one has no data yet.
        let fm = FileManager.default
        let oldDir = dataDirectory.deletingLastPathComponent().appendingPathComponent(legacyFolder, isDirectory: true)
        let newData = dataDirectory.appendingPathComponent("data.json")
        if !fm.fileExists(atPath: newData.path), fm.fileExists(atPath: oldDir.path) {
            try? fm.createDirectory(at: dataDirectory, withIntermediateDirectories: true)
            for item in (try? fm.contentsOfDirectory(at: oldDir, includingPropertiesForKeys: nil)) ?? [] {
                let dest = dataDirectory.appendingPathComponent(item.lastPathComponent)
                if !fm.fileExists(atPath: dest.path) { try? fm.copyItem(at: item, to: dest) }
            }
        }

        // Launch at login: re-register under the new identifier if the old one was enabled.
        DispatchQueue.global(qos: .utility).async {
            guard legacyLoginItemEnabled() else { return }
            DispatchQueue.main.async { try? SMAppService.mainApp.register() }
        }

        d.set(true, forKey: doneKey)
    }

    /// Reads the system's background-items list (no admin rights needed) for the old login item.
    private static func legacyLoginItemEnabled() -> Bool {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/sfltool")
        p.arguments = ["dumpbtm"]
        let out = Pipe()
        p.standardOutput = out
        p.standardError = Pipe()
        guard (try? p.run()) != nil else { return false }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        while p.isRunning { usleep(10_000) }
        let text = String(decoding: data, as: UTF8.self)
        // Find the block for the old app (not the helper) and check that it is enabled.
        for block in text.components(separatedBy: "\n\n") where block.contains("Bundle Identifier: \(legacyDomain)") {
            if block.contains("Disposition: [enabled") { return true }
        }
        return false
    }
}
