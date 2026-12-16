import Foundation
import IOKit.hid

let sonixVendor = 0x0C45
let wiredProduct = 0x8006
let dongleProduct = 0xFEFE

struct HIDEntry {
    let device: IOHIDDevice

    func int(_ key: String) -> Int {
        (IOHIDDeviceGetProperty(device, key as CFString) as? NSNumber)?.intValue ?? 0
    }

    var product: Int { int(kIOHIDProductIDKey) }
    var usagePage: Int { int(kIOHIDPrimaryUsagePageKey) }
    var usage: Int { int(kIOHIDPrimaryUsageKey) }
    var maxFeature: Int { int(kIOHIDMaxFeatureReportSizeKey) }
    var maxOutput: Int { int(kIOHIDMaxOutputReportSizeKey) }
    var maxInput: Int { int(kIOHIDMaxInputReportSizeKey) }
    var location: Int { int(kIOHIDLocationIDKey) }
}

func sonixDevices() -> [HIDEntry] {
    let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    IOHIDManagerSetDeviceMatching(manager, [kIOHIDVendorIDKey: sonixVendor] as CFDictionary)
    let set = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice> ?? []
    return set.map(HIDEntry.init).sorted { ($0.product, $0.usagePage) < ($1.product, $1.usagePage) }
}

enum HIDError: Error, CustomStringConvertible {
    case notFound(String)
    case openFailed(IOReturn)
    case io(String, IOReturn)

    var description: String {
        switch self {
        case .notFound(let what): return "No \(what) found. Is it plugged in?"
        case .openFailed(let code): return String(format: "Could not open the keyboard (0x%08x). Grant Input Monitoring to your terminal in System Settings > Privacy & Security.", code)
        case .io(let what, let code): return String(format: "%@ failed (0x%08x)", what, code)
        }
    }
}

func open(_ entry: HIDEntry) throws -> IOHIDDevice {
    let result = IOHIDDeviceOpen(entry.device, IOOptionBits(kIOHIDOptionsTypeNone))
    guard result == kIOReturnSuccess else { throw HIDError.openFailed(result) }
    return entry.device
}

final class WiredKeyboard {
    private let device: IOHIDDevice

    init() throws {
        guard let entry = sonixDevices().first(where: { $0.product == wiredProduct && $0.maxFeature >= 64 }) else {
            throw HIDError.notFound("wired ATTACK SHARK X66 (USB)")
        }
        device = try open(entry)
    }

    func command(_ bytes: [UInt8]) throws {
        var report = bytes + [UInt8](repeating: 0, count: 64 - bytes.count)
        try setFeature(report)
        usleep(5_000)
        var length = CFIndex(report.count)
        _ = IOHIDDeviceGetReport(device, kIOHIDReportTypeFeature, 0, &report, &length)
    }

    func sendFrame(_ colors: [(light: UInt8, color: RGB)]) throws {
        try command([0x04, 0x20, 0, 0, 0, 0, 0, 0, 0x08])
        var payload = [UInt8](repeating: 0, count: 512)
        for (i, key) in colors.enumerated() {
            payload.replaceSubrange(i * 4..<i * 4 + 4, with: [key.light, key.color.r, key.color.g, key.color.b])
        }
        for chunk in stride(from: 0, to: payload.count, by: 64) {
            try setFeature(Array(payload[chunk..<chunk + 64]))
            usleep(2_000)
        }
        try command([0x04, 0x02])
    }

    private func setFeature(_ report: [UInt8]) throws {
        let result = IOHIDDeviceSetReport(device, kIOHIDReportTypeFeature, 0, report, report.count)
        guard result == kIOReturnSuccess else { throw HIDError.io("Feature report", result) }
    }
}

final class DongleKeyboard {
    private let device: IOHIDDevice
    private let reportSize: Int

    init() throws {
        guard let entry = sonixDevices().first(where: { $0.product == dongleProduct && $0.maxOutput >= 32 }) else {
            throw HIDError.notFound("ATTACK SHARK X66 2.4G dongle")
        }
        reportSize = entry.maxOutput
        device = try open(entry)
    }

    func sendMusic(foreMode: UInt8, backMode: UInt8, amplitude: UInt8, heights: [UInt8]) throws {
        var payload = [UInt8](repeating: 0, count: reportSize)
        payload.replaceSubrange(0..<6, with: [0x0B, 0x1C, 0x00, foreMode, backMode, amplitude])
        for (i, h) in heights.prefix(21).enumerated() { payload[6 + i] = h }
        payload[31] = payload[0..<31].reduce(0) { $0 &+ $1 }
        let result = IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, 0, payload, payload.count)
        guard result == kIOReturnSuccess else { throw HIDError.io("Output report", result) }
    }
}
