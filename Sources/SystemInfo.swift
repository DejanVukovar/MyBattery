import Foundation
import IOKit

enum SystemInfo {
    static let author = "Dejan Njegić"
    static let email = "dejan.njegic@hotmail.com"
    static let facebook = URL(string: "https://www.facebook.com/profile.php?id=61596785024731")!
    static let appName = "My Battery"

    static var appVersion: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "2.0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""
        return b.isEmpty ? v : "\(v) (\(b))"
    }

    static func sysctl(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return nil }
        return String(cString: buffer)
    }

    static var modelIdentifier: String { sysctl("hw.model") ?? L("unknown") }

    /// Marketing name such as "MacBook Air (M2, 2022)" from the device tree, if available.
    static var modelName: String? {
        let entry = IORegistryEntryFromPath(kIOMainPortDefault, "IODeviceTree:/product")
        guard entry != 0 else { return nil }
        defer { IOObjectRelease(entry) }
        guard let data = IORegistryEntryCreateCFProperty(entry, "product-name" as CFString,
                                                         kCFAllocatorDefault, 0)?
                .takeRetainedValue() as? Data
        else { return nil }
        let name = String(decoding: data, as: UTF8.self).trimmingCharacters(in: CharacterSet(charactersIn: "\0"))
        return name.isEmpty ? nil : name
    }

    static var serialNumber: String? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPlatformExpertDevice"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        return IORegistryEntryCreateCFProperty(service, "IOPlatformSerialNumber" as CFString,
                                               kCFAllocatorDefault, 0)?.takeRetainedValue() as? String
    }

    static var chip: String { sysctl("machdep.cpu.brand_string") ?? L("unknown") }
    static var cores: Int { ProcessInfo.processInfo.processorCount }
    static var memory: UInt64 { ProcessInfo.processInfo.physicalMemory }
    static var computerName: String { Host.current().localizedName ?? L("unknown") }
    static var macOS: String { ProcessInfo.processInfo.operatingSystemVersionString }
    static var uptime: TimeInterval { ProcessInfo.processInfo.systemUptime }
}
