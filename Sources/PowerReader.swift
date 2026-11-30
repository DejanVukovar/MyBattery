import Foundation
import IOKit
import IOKit.ps

/// Everything we can read about the internal battery right now.
struct BatteryDetails: Equatable {
    var percent: Int
    var onBattery: Bool
    var isCharging: Bool
    var fullyCharged: Bool
    var timeToEmpty: Int?        // minutes
    var timeToFull: Int?         // minutes
    var healthString: String?    // "Good", "Fair", "Poor", "Check Battery" from IOPS
    var cycleCount: Int?
    var designCycleCount: Int = 1000
    var designCapacity: Int?     // mAh
    var maxCapacity: Int?        // mAh (full charge capacity)
    var currentCapacity: Int?    // mAh
    var voltage: Double?         // V
    var amperage: Double?        // A, negative = discharging
    var temperature: Double?     // °C
    var serial: String?
    var adapterWatts: Int?
    var adapterName: String?

    enum Condition { case good, fair, poor, service }

    var state: PowerState {
        if onBattery { return .battery }
        return isCharging ? .charging : .full
    }

    var healthPercent: Double? {
        guard let m = maxCapacity, let d = designCapacity, d > 0 else { return nil }
        return Double(m) / Double(d) * 100
    }

    var watts: Double? {
        guard let v = voltage, let a = amperage else { return nil }
        return v * a
    }

    var condition: Condition? {
        if let h = healthString?.lowercased() {
            if h.contains("check") || h.contains("service") { return .service }
            if h == "poor" { return .poor }
            if h == "fair" { return .fair }
            if h == "good" { return .good }
        }
        guard let p = healthPercent else { return nil }
        if p >= 80 { return .good }
        if p >= 60 { return .fair }
        return .poor
    }
}

enum PowerState: String, Codable {
    case battery, charging, full, none
}

enum BatteryReader {
    static func read() -> BatteryDetails? {
        guard var details = readPowerSource() else { return nil }
        readRegistry(into: &details)
        readAdapter(into: &details)
        return details
    }

    /// Basic state from the IOPowerSources API.
    private static func readPowerSource() -> BatteryDetails? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef]
        else { return nil }

        for source in list {
            guard let desc = IOPSGetPowerSourceDescription(info, source)?
                    .takeUnretainedValue() as? [String: Any],
                  (desc["Type"] as? String) == "InternalBattery"
            else { continue }

            let current = desc["Current Capacity"] as? Int ?? 0
            let max = desc["Max Capacity"] as? Int ?? 100
            let percent = max > 0 ? Int((Double(current) / Double(max) * 100).rounded()) : current
            let toEmpty = desc["Time to Empty"] as? Int
            let toFull = desc["Time to Full Charge"] as? Int

            return BatteryDetails(
                percent: percent,
                onBattery: (desc["Power Source State"] as? String) == "Battery Power",
                isCharging: desc["Is Charging"] as? Bool ?? false,
                fullyCharged: desc["Is Charged"] as? Bool ?? false,
                timeToEmpty: (toEmpty ?? -1) > 0 ? toEmpty : nil,
                timeToFull: (toFull ?? -1) > 0 ? toFull : nil,
                healthString: desc["BatteryHealth"] as? String
            )
        }
        return nil
    }

    /// Detailed values from the AppleSmartBattery entry in the IORegistry.
    /// Newer macOS versions also keep some values in a nested "BatteryData" dictionary.
    private static func readRegistry(into d: inout BatteryDetails) {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return }
        defer { IOObjectRelease(service) }

        var props: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(service, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let dict = props?.takeRetainedValue() as? [String: Any]
        else { return }
        let nested = dict["BatteryData"] as? [String: Any] ?? [:]

        func number(_ key: String) -> NSNumber? {
            (dict[key] as? NSNumber) ?? (nested[key] as? NSNumber)
        }
        func int(_ key: String) -> Int? { number(key)?.intValue }
        /// Signed 16/32-bit values can be stored as large unsigned numbers.
        func signed(_ key: String) -> Int? {
            guard let n = number(key) else { return nil }
            let v = n.int64Value
            if v > Int64(Int32.max) { return Int(Int32(truncatingIfNeeded: v)) }
            return Int(v)
        }

        d.cycleCount = int("CycleCount")
        if let dc = int("DesignCycleCount9C"), dc > 0 { d.designCycleCount = dc }
        d.designCapacity = int("DesignCapacity")

        if let raw = int("AppleRawMaxCapacity"), raw > 100 {
            d.maxCapacity = raw
        } else if let nominal = int("NominalChargeCapacity"), nominal > 100 {
            d.maxCapacity = nominal
        } else if let m = int("MaxCapacity"), m > 100 {
            d.maxCapacity = m
        }

        if let raw = int("AppleRawCurrentCapacity"), raw > 100 {
            d.currentCapacity = raw
        } else if let c = int("CurrentCapacity"), c > 100 {
            d.currentCapacity = c
        } else if let m = d.maxCapacity {
            d.currentCapacity = m * d.percent / 100
        }

        if let mv = int("Voltage"), mv > 0 { d.voltage = Double(mv) / 1000 }
        if let ma = signed("Amperage") ?? signed("InstantAmperage") { d.amperage = Double(ma) / 1000 }

        if let t = int("Temperature") ?? int("VirtualTemperature"), t > 0 {
            var celsius = Double(t) / 100
            if celsius > 150 { celsius = Double(t) / 10 - 273.15 } // value in deci-Kelvin
            if celsius > 0 && celsius < 100 { d.temperature = celsius }
        }
        // Apple silicon Macs don't put the temperature in the registry; the SMC battery sensors have it.
        if d.temperature == nil { d.temperature = SMC.batteryTemperature() }

        d.serial = (dict["Serial"] as? String) ?? (dict["BatterySerialNumber"] as? String)
            ?? (nested["Serial"] as? String)
    }

    private static func readAdapter(into d: inout BatteryDetails) {
        guard !d.onBattery,
              let details = IOPSCopyExternalPowerAdapterDetails()?.takeRetainedValue() as? [String: Any]
        else { return }
        if let w = details["Watts"] as? Int, w > 0 { d.adapterWatts = w }
        d.adapterName = details["Name"] as? String
    }
}
