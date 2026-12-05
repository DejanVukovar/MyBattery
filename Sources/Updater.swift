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

    /// The version shown to people (e.g. "3.6").
    static var displayVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    /// The version the updater compares with the release tag. A corrected build of the same version
    /// gets a letter (Info.plist MBUpdateVersion "3.6a", release tag v3.6a) while it still shows "3.6".
    static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "MBUpdateVersion") as? String ?? displayVersion
    }

    /// "3.6a" → "3.6" for display.
    static func shown(_ v: String) -> String {
        v.split(separator: ".").map { String($0.prefix { $0.isNumber }) }.joined(separator: ".")
    }

    static let frequencyKey = "updateEveryHours"   // 6 (default, ~4x a day), 24 or 168
    static let windowKey = "updateWindow"          // 0 any time, 1 night 0-6, 2 morning 6-12, 3 afternoon 12-18, 4 evening 18-24
    static var checkEvery: TimeInterval {
        let h = UserDefaults.standard.object(forKey: frequencyKey) as? Int ?? 6
        return Double([6, 24, 168].contains(h) ? h : 6) * 3600
    }
    /// The chosen time of day for automatic installs (a manual install works any time).
    static func inWindow(_ date: Date = Date()) -> Bool {
        let w = UserDefaults.standard.integer(forKey: windowKey)
        guard (1...4).contains(w) else { return true }
        let h = Calendar.current.component(.hour, from: date)
        return h >= (w - 1) * 6 && h < w * 6
    }
    static let featureWait: TimeInterval = 7 * 86400         // new feature versions: once a week
    static let weekly: TimeInterval = featureWait
    private static let featureSinceKey = "updateFeatureSince"  // "3.6|<unix time>": when this x.y first ran
    private var timer: Timer?

    /// "3.6.1", "3.6a" → "3.6": the feature version (first two numbers).
    static func featureVersion(_ v: String) -> String {
        shown(v).split(separator: ".").prefix(2).map(String.init).joined(separator: ".")
    }

    /// A fix of the version we run (3.6 → 3.6.1, 3.6a) installs right away; a new feature version
    /// (3.6 → 3.7) only once this feature version has been in use for a week.
    static func installsNow(_ latest: String) -> Bool {
        if featureVersion(latest) == featureVersion(currentVersion) { return true }
        return Date().timeIntervalSince(featureSince) >= featureWait
    }

    /// When the current feature version (x.y) first ran on this Mac.
    static var featureSince: Date {
        let d = UserDefaults.standard, mine = featureVersion(currentVersion)
        let p = (d.string(forKey: featureSinceKey) ?? "").split(separator: "|")
        if p.count == 2, String(p[0]) == mine, let t = Double(p[1]) { return Date(timeIntervalSince1970: t) }
        let now = Date()
        d.set("\(mine)|\(now.timeIntervalSince1970)", forKey: featureSinceKey)
        return now
    }

    /// Schedule: right away on the first launch after install (no lastUpdateCheck yet), then about every
    /// 6 hours, evaluated a few seconds after launch, hourly and on wake from sleep. Fixes (3.6.1) install
    /// at once; a new feature version (3.7) installs once the current one has run for a week.
    /// The manual check (version button) also updates lastUpdateCheck.
    func start() {
        guard timer == nil else { return }
        _ = Self.featureSince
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

    /// Checks when there was never a check, or 6 hours have passed since the last one.
    func checkIfDue() {
        guard Settings.bool(Settings.autoCheckUpdates, default: true) else { return }
        // An update found earlier, waiting for the chosen time of day.
        if case .available = status, let l = latest, Settings.bool(Settings.autoInstallUpdates, default: true),
           Self.inWindow(), Self.installsNow(l.version) {
            Task { await install() }
            return
        }
        if let last = lastCheck, Date().timeIntervalSince(last) < Self.checkEvery { return }
        Task { await check(installIfFound: Settings.bool(Settings.autoInstallUpdates, default: true), automatic: true) }
    }

    func check(installIfFound: Bool, automatic: Bool = false) async {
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
            status = .available(Self.shown(version))
            if installIfFound && (!automatic || (Self.installsNow(version) && Self.inWindow())) { await install() }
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

    /// Compares versions like 3.6, 3.6a, 3.6.1: all numbers first (missing parts count as 0), then the
    /// letter of a corrected build ("" < "a" < "b"). So 3.7 > 3.6.1a > 3.6.1 > 3.6b > 3.6a > 3.6, and
    /// "2.10" > "2.9". (Before 3.6b the letter was compared part by part, so 3.6.1 counted as older than 3.6a.)
    static func isNewer(_ a: String, than b: String) -> Bool {
        func parts(_ v: String) -> (nums: [Int], letter: String) {
            var nums: [Int] = [], letter = ""
            for c in v.split(separator: ".") {
                let digits = c.prefix { $0.isNumber }
                nums.append(Int(digits) ?? 0)
                letter = String(c.dropFirst(digits.count)).lowercased()
            }
            return (nums, letter)
        }
        let pa = parts(a), pb = parts(b)
        for i in 0..<max(pa.nums.count, pb.nums.count) {
            let x = i < pa.nums.count ? pa.nums[i] : 0, y = i < pb.nums.count ? pb.nums[i] : 0
            if x != y { return x > y }
        }
        return pa.letter > pb.letter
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
