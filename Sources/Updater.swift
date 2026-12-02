import AppKit
import CryptoKit
import Foundation

/// Updates My Battery from the public GitHub releases of DejanVukovar/MyBattery.
///
/// Safety rules:
/// - HTTPS only, from api.github.com / github.com release assets of this one repository; no token.
/// - The .dmg is installed only if its SHA-256 matches the "<dmg>.sha256" asset of the same release.
/// - The app inside must have this app's bundle identifier.
/// - Only the app bundle is replaced; user data in ~/Library/Application Support is never touched.
@MainActor
final class Updater: ObservableObject {
    static let shared = Updater()
    static let repo = "DejanVukovar/MyBattery"

    enum Status: Equatable {
        case idle, checking, upToDate, available(String), installing, failed(String)
    }

    @Published private(set) var status: Status = .idle
    @Published private(set) var lastCheck: Date? = UserDefaults.standard.object(forKey: Settings.lastUpdateCheck) as? Date
    private var latest: (version: String, dmg: URL, sha: URL, name: String)?

    static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    static let weekly: TimeInterval = 7 * 86400
    private var timer: Timer?

    /// Schedule: right away on the first launch after install (no lastUpdateCheck yet), then once
    /// every 7 days, evaluated a few seconds after launch, hourly and on wake from sleep.
    /// The manual check (version button) also updates lastUpdateCheck.
    func start() {
        guard timer == nil else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in self?.checkIfDue() }
        let t = Timer(timeInterval: 3600, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.checkIfDue() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification,
                                                          object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.checkIfDue() }
        }
    }

    /// Checks when there was never a check, or 7 days have passed since the last one.
    func checkIfDue() {
        guard Settings.bool(Settings.autoCheckUpdates, default: true) else { return }
        if let last = lastCheck, Date().timeIntervalSince(last) < Self.weekly { return }
        Task { await check(installIfFound: Settings.bool(Settings.autoInstallUpdates, default: true)) }
    }

    func check(installIfFound: Bool) async {
        guard status != .checking && status != .installing else { return }
        status = .checking
        do {
            var req = URLRequest(url: URL(string: "https://api.github.com/repos/\(Self.repo)/releases/latest")!)
            req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            req.setValue("MyBattery-Updater", forHTTPHeaderField: "User-Agent")
            req.timeoutInterval = 30
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard (resp as? HTTPURLResponse)?.statusCode == 200,
                  let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let tag = json["tag_name"] as? String,
                  let assets = json["assets"] as? [[String: Any]]
            else { throw UpdateError.message(L("update_failed", "GitHub")) }
            markChecked()
            let version = tag.trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
            guard Self.isNewer(version, than: Self.currentVersion) else { status = .upToDate; return }

            func asset(_ match: (String) -> Bool) -> (String, URL)? {
                for a in assets {
                    if let n = a["name"] as? String, match(n),
                       let u = (a["browser_download_url"] as? String).flatMap(URL.init(string:)),
                       u.scheme == "https", u.host == "github.com" { return (n, u) }
                }
                return nil
            }
            guard let (dmgName, dmgURL) = asset({ $0.hasSuffix(".dmg") }) else { status = .upToDate; return }
            guard let (_, shaURL) = asset({ $0 == dmgName + ".sha256" }) else {
                throw UpdateError.message(L("update_unverified"))
            }
            latest = (version, dmgURL, shaURL, dmgName)
            status = .available(version)
            if installIfFound { await install() }
        } catch {
            markChecked()
            status = .failed(Self.describe(error))
        }
    }

    func install() async {
        guard let latest else { return }
        status = .installing
        let fm = FileManager.default
        let work = fm.temporaryDirectory.appendingPathComponent("MyBatteryUpdate-\(UUID().uuidString)")
        do {
            try fm.createDirectory(at: work, withIntermediateDirectories: true)
            defer { try? fm.removeItem(at: work) }

            // 1. Expected checksum.
            let (shaData, _) = try await URLSession.shared.data(from: latest.sha)
            let expected = String(decoding: shaData, as: UTF8.self)
                .split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\t" }).first.map(String.init)?.lowercased() ?? ""
            guard expected.count == 64, expected.allSatisfy({ $0.isHexDigit }) else {
                throw UpdateError.message(L("update_unverified"))
            }

            // 2. Download and verify the disk image.
            let (tmp, _) = try await URLSession.shared.download(from: latest.dmg)
            let dmg = work.appendingPathComponent(latest.name)
            try fm.moveItem(at: tmp, to: dmg)
            let digest = SHA256.hash(data: try Data(contentsOf: dmg)).map { String(format: "%02x", $0) }.joined()
            guard digest == expected else { throw UpdateError.message(L("update_unverified")) }

            // 3. Mount, check the app, copy it next to the running one, then swap.
            let mount = work.appendingPathComponent("mnt")
            try fm.createDirectory(at: mount, withIntermediateDirectories: true)
            try await Self.run("/usr/bin/hdiutil", ["attach", "-nobrowse", "-readonly", "-noautoopen",
                                                    "-mountpoint", mount.path, dmg.path])
            defer { _ = try? Self.runSync("/usr/bin/hdiutil", ["detach", mount.path, "-force"]) }
            guard let newApp = try fm.contentsOfDirectory(at: mount, includingPropertiesForKeys: nil)
                    .first(where: { $0.pathExtension == "app" }),
                  Bundle(url: newApp)?.bundleIdentifier == Bundle.main.bundleIdentifier
            else { throw UpdateError.message(L("update_unverified")) }

            let target = Bundle.main.bundleURL
            let staged = target.deletingLastPathComponent().appendingPathComponent(".MyBattery-update.app")
            try? fm.removeItem(at: staged)
            try await Self.run("/usr/bin/ditto", [newApp.path, staged.path])
            _ = try fm.replaceItemAt(target, withItemAt: staged)

            // 4. Clean up now: terminate() below ends the process before deferred cleanup would run.
            _ = try? Self.runSync("/usr/bin/hdiutil", ["detach", mount.path, "-force"])
            try? fm.removeItem(at: work)

            // 5. Relaunch the new version.
            let path = target.path.replacingOccurrences(of: "'", with: "'\\''")
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/bin/sh")
            p.arguments = ["-c", "sleep 1; /usr/bin/open '\(path)'"]
            try p.run()
            NSApplication.shared.terminate(nil)
        } catch {
            status = .failed(Self.describe(error))
        }
    }

    // MARK: Helpers

    private func markChecked() {
        lastCheck = Date()
        UserDefaults.standard.set(lastCheck, forKey: Settings.lastUpdateCheck)
    }

    enum UpdateError: Error { case message(String) }

    private static func describe(_ e: Error) -> String {
        if case UpdateError.message(let m) = e { return m }
        return L("update_failed", e.localizedDescription)
    }

    /// "2.10" > "2.9"; missing parts count as 0.
    static func isNewer(_ a: String, than b: String) -> Bool {
        let pa = a.split(separator: ".").map { Int($0) ?? 0 }, pb = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(pa.count, pb.count) {
            let x = i < pa.count ? pa[i] : 0, y = i < pb.count ? pb[i] : 0
            if x != y { return x > y }
        }
        return false
    }

    /// Runs a command off the main thread.
    private static func run(_ path: String, _ args: [String]) async throws {
        try await Task.detached { try runSync(path, args) }.value
    }

    @discardableResult
    nonisolated private static func runSync(_ path: String, _ args: [String]) throws -> Int32 {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        p.standardOutput = Pipe()
        let err = Pipe()
        p.standardError = err
        try p.run()
        while p.isRunning { usleep(20_000) }
        if p.terminationStatus != 0 {
            let msg = String(decoding: err.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            throw UpdateError.message(msg.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return p.terminationStatus
    }
}
