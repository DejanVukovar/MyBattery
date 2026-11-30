import Foundation
import IOKit

/// Minimal read-only access to the System Management Controller (no root needed).
enum SMC {
    private struct KeyData {
        typealias Bytes32 = (UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
                             UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
                             UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
                             UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8)
        var key: UInt32 = 0
        var vers = (UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt16(0))
        var pLimitData = (UInt16(0), UInt16(0), UInt32(0), UInt32(0), UInt32(0))
        var keyInfo = (dataSize: UInt32(0), dataType: UInt32(0), dataAttributes: UInt8(0))
        var keyInfoPadding = (UInt8(0), UInt8(0), UInt8(0)) // C struct padding
        var result: UInt8 = 0
        var status: UInt8 = 0
        var data8: UInt8 = 0
        var data32: UInt32 = 0
        var bytes: Bytes32 = (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                              0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
    }

    private static func fourCC(_ s: String) -> UInt32 {
        s.utf8.reduce(0) { $0 << 8 | UInt32($1) }
    }

    private static func call(_ conn: io_connect_t, _ input: inout KeyData) -> KeyData? {
        var output = KeyData()
        var outSize = MemoryLayout<KeyData>.stride
        let r = IOConnectCallStructMethod(conn, 2, &input, MemoryLayout<KeyData>.stride, &output, &outSize)
        return r == kIOReturnSuccess && output.result == 0 ? output : nil
    }

    /// Reads a numeric SMC key ("sp78", "flt ", "ui8 ", "ui16", "ui32").
    static func value(_ conn: io_connect_t, _ key: String) -> Double? {
        var input = KeyData()
        input.key = fourCC(key)
        input.data8 = 9 // read key info
        guard let info = call(conn, &input) else { return nil }
        let size = info.keyInfo.dataSize, type = info.keyInfo.dataType
        input.keyInfo.dataSize = size
        input.data8 = 5 // read bytes
        guard let out = call(conn, &input) else { return nil }
        let b = withUnsafeBytes(of: out.bytes) { Array($0) }
        switch type {
        case fourCC("sp78") where size == 2:
            return Double(Int16(bitPattern: UInt16(b[0]) << 8 | UInt16(b[1]))) / 256
        case fourCC("flt ") where size == 4:
            return Double(Float(bitPattern: UInt32(b[0]) | UInt32(b[1]) << 8 | UInt32(b[2]) << 16 | UInt32(b[3]) << 24))
        case fourCC("ui8 "): return Double(b[0])
        case fourCC("ui16"): return Double(UInt16(b[0]) << 8 | UInt16(b[1]))
        case fourCC("ui32"): return Double(UInt32(b[0]) << 24 | UInt32(b[1]) << 16 | UInt32(b[2]) << 8 | UInt32(b[3]))
        default: return nil
        }
    }

    static func withConnection<T>(_ body: (io_connect_t) -> T?) -> T? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        var conn: io_connect_t = 0
        guard IOServiceOpen(service, mach_task_self_, 0, &conn) == kIOReturnSuccess else { return nil }
        defer { IOServiceClose(conn) }
        return body(conn)
    }

    /// Battery temperature in °C: average of the valid battery sensors (TB0T, TB1T, TB2T).
    static func batteryTemperature() -> Double? {
        withConnection { conn in
            let vals = ["TB0T", "TB1T", "TB2T"].compactMap { value(conn, $0) }.filter { $0 > 5 && $0 < 80 }
            return vals.isEmpty ? nil : vals.reduce(0, +) / Double(vals.count)
        }
    }
}
