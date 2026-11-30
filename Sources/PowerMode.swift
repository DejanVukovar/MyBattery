import Foundation

/// Energy mode (Low Power / Automatic) per power source, like System Settings > Battery > Energy Mode.
/// Reading needs no root. Changing it goes through a tiny root helper that is installed once with the
/// standard macOS administrator prompt; after that no password is asked again.
///
/// The helper is a LaunchDaemon running a root-owned shell script. It watches one request file and
/// only accepts the lines "b 0", "b 1", "c 0", "c 1" (battery / adapter, Low Power off / on), which it
/// passes to `pmset`. It runs at boot too, so the chosen modes are re-applied after a restart.
enum PowerMode {
    enum Source: String { case battery = "b", adapter = "c" }

    static let label = "io.github.mybattery.helper"
    static let scriptPath = "/Library/PrivilegedHelperTools/io.github.mybattery.helper.sh"
    static let plistPath = "/Library/LaunchDaemons/io.github.mybattery.helper.plist"
    /// Helper installed by versions before 2.7; removed when the new one is installed or on uninstall.
    static let legacyLabel = "com.dejan.mojabaterija.helper"
    static let legacyScriptPath = "/Library/PrivilegedHelperTools/com.dejan.mojabaterija.helper.sh"
    static let legacyPlistPath = "/Library/LaunchDaemons/com.dejan.mojabaterija.helper.plist"
    static let requestDir = "/Library/Application Support/MyBattery"
    static let requestPath = requestDir + "/powermode"

    /// Whether this Mac supports Low Power Mode at all.
    static let isSupported: Bool = run("/usr/bin/pmset", ["-g", "cap"])?.contains("lowpowermode") ?? false

    static var legacyHelperInstalled: Bool { FileManager.default.fileExists(atPath: legacyPlistPath) }

    static var helperInstalled: Bool {
        FileManager.default.fileExists(atPath: plistPath) && FileManager.default.isWritableFile(atPath: requestPath)
    }

    /// Current Low Power Mode setting per power source (nil = not reported).
    static func read() -> (battery: Bool?, adapter: Bool?) {
        guard let out = run("/usr/bin/pmset", ["-g", "custom"]) else { return (nil, nil) }
        var section = ""
        var battery: Bool?, adapter: Bool?
        for line in out.split(separator: "\n") {
            let t = line.trimmingCharacters(in: .whitespaces)
            if t.hasSuffix(":") { section = t; continue }
            let parts = t.split(separator: " ", omittingEmptySubsequences: true)
            guard parts.count == 2, parts[0] == "lowpowermode" else { continue }
            let on = parts[1] == "1"
            if section.hasPrefix("Battery") { battery = on } else if section.hasPrefix("AC") { adapter = on }
        }
        return (battery, adapter)
    }

    /// Requests both modes. Installs the helper first if needed (one password prompt).
    /// Returns nil on success, "" if the user cancelled, or an error message.
    static func apply(battery: Bool, adapter: Bool) -> String? {
        let request = "b \(battery ? 1 : 0)\nc \(adapter ? 1 : 0)\n"
        if helperInstalled {
            do {
                try request.write(toFile: requestPath, atomically: false, encoding: .utf8)
                return nil
            } catch { return error.localizedDescription }
        }
        return install(initialRequest: request)
    }

    // MARK: - Helper install / uninstall

    private static let script = """
    #!/bin/sh
    # My Battery helper: applies the Low Power Mode choice made in the app. Does nothing else.
    F="\(requestPath)"
    [ -f "$F" ] || exit 0
    while read -r src val; do
      case "$src" in b|c) ;; *) continue ;; esac
      case "$val" in 0|1) ;; *) continue ;; esac
      /usr/bin/pmset -"$src" lowpowermode "$val"
    done < "$F"
    exit 0

    """

    private static let plist = """
    <?xml version="1.0" encoding="UTF-8"?>
    <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
    <plist version="1.0">
    <dict>
        <key>Label</key><string>\(label)</string>
        <key>ProgramArguments</key><array><string>/bin/sh</string><string>\(scriptPath)</string></array>
        <key>WatchPaths</key><array><string>\(requestPath)</string></array>
        <key>RunAtLoad</key><true/>
        <key>ThrottleInterval</key><integer>1</integer>
    </dict>
    </plist>

    """

    private static func install(initialRequest: String) -> String? {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("MyBatteryHelper-\(UUID().uuidString)")
        do {
            try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
            try script.write(to: tmp.appendingPathComponent("helper.sh"), atomically: true, encoding: .utf8)
            try plist.write(to: tmp.appendingPathComponent("helper.plist"), atomically: true, encoding: .utf8)
            try initialRequest.write(to: tmp.appendingPathComponent("request"), atomically: true, encoding: .utf8)
        } catch { return error.localizedDescription }
        defer { try? FileManager.default.removeItem(at: tmp) }
        let t = tmp.path
        let user = NSUserName()
        let commands = """
        set -e
        mkdir -p /Library/PrivilegedHelperTools '\(requestDir)'
        install -o root -g wheel -m 755 '\(t)/helper.sh' '\(scriptPath)'
        install -o root -g wheel -m 644 '\(t)/helper.plist' '\(plistPath)'
        chown root:wheel '\(requestDir)'; chmod 755 '\(requestDir)'
        rm -f '\(requestPath)'
        install -o '\(user)' -g staff -m 644 '\(t)/request' '\(requestPath)'
        launchctl bootout system/\(legacyLabel) 2>/dev/null || true
        rm -f '\(legacyPlistPath)' '\(legacyScriptPath)'
        launchctl bootout system/\(label) 2>/dev/null || true
        launchctl bootstrap system '\(plistPath)'
        """
        return admin(commands, workDir: tmp)
    }

    /// Removes the helper. The current energy modes stay as they are.
    static func uninstall() -> String? {
        admin("""
        launchctl bootout system/\(label) 2>/dev/null || true
        launchctl bootout system/\(legacyLabel) 2>/dev/null || true
        rm -f '\(plistPath)' '\(scriptPath)' '\(legacyPlistPath)' '\(legacyScriptPath)' '\(requestPath)'
        rmdir '\(requestDir)' 2>/dev/null || true
        """, workDir: FileManager.default.temporaryDirectory)
    }

    /// Runs commands as root after the standard macOS administrator prompt.
    private static func admin(_ commands: String, workDir: URL) -> String? {
        let file = workDir.appendingPathComponent("mybattery-admin-\(UUID().uuidString).sh")
        do { try commands.write(to: file, atomically: true, encoding: .utf8) } catch { return error.localizedDescription }
        defer { try? FileManager.default.removeItem(at: file) }
        let script = "do shell script \"/bin/sh \" & quoted form of \"\(file.path)\" with administrator privileges"
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        p.arguments = ["-e", script]
        let err = Pipe()
        p.standardError = err
        p.standardOutput = Pipe()
        do { try p.run() } catch { return error.localizedDescription }
        waitWithoutRunLoop(p)
        if p.terminationStatus == 0 { return nil }
        let msg = String(decoding: err.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        return msg.contains("-128") ? "" : msg.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Process.waitUntilExit() runs the current run loop while waiting, which can re-enter
    /// SwiftUI in the middle of an update. Poll instead.
    private static func waitWithoutRunLoop(_ p: Process) {
        while p.isRunning { usleep(5_000) }
    }

    private static func run(_ path: String, _ args: [String]) -> String? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        let out = Pipe()
        p.standardOutput = out
        p.standardError = Pipe()
        do { try p.run() } catch { return nil }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        waitWithoutRunLoop(p)
        return String(decoding: data, as: UTF8.self)
    }
}
