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

final class WiredKeyboard: LightingKeyboard {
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
            try setFeatureWhenReady(Array(payload[chunk..<chunk + 64]))
        }
        try command([0x04, 0x02])
    }

    func setEffect(_ effect: Effect, color: RGB, colorful: Bool, brightness: UInt8, speed: UInt8, direction: Direction) throws {
        try writeLightMode(lightRecord(effect, color: color, colorful: colorful, brightness: brightness, speed: speed, direction: direction))
    }

    func setUserLight(_ colors: [UInt8: RGB], brightness: UInt8) throws {
        try writeLightMode(userLightRecord(brightness: brightness))
        let payload = userLightPayload(colors)
        try lightingCommand([0x04, 0x18])
        try lightingCommand([0x04, 0x23, 0, 0, 0, 0, 0, 0, 0x09])
        for chunk in stride(from: 0, to: payload.count, by: 64) {
            try setFeatureWhenReady(Array(payload[chunk..<chunk + 64]))
        }
        try lightingCommand([0x04, 0x02])
        try lightingCommand([0x04, 0xF0])
    }

    func readColors() throws -> [UInt8: RGB] {
        usleep(35_000)
        try setFeature(padded([0x04, 0xF5, 0, 0, 0, 0, 0, 0, 0x09]))
        var acknowledged = false
        for _ in 0..<10 where !acknowledged {
            usleep(5_000)
            acknowledged = try getFeature()[3] == 0x01
        }
        guard acknowledged else { throw HIDError.io("Color read", kIOReturnNotResponding) }
        var payload: [UInt8] = []
        for _ in 0..<9 { payload += try getFeature() }
        try lightingCommand([0x04, 0x02])
        return Dictionary(uniqueKeysWithValues: x66Keys.map { key in
            let i = Int(key.light) * 4
            return (key.light, RGB(r: unscaled(payload[i + 1]), g: unscaled(payload[i + 2]), b: unscaled(payload[i + 3])))
        })
    }

    private func unscaled(_ value: UInt8) -> UInt8 {
        UInt8(min(255, (Int(value) * 128 + 126) / 127))
    }

    private func writeLightMode(_ record: [UInt8]) throws {
        try lightingCommand([0x04, 0x18])
        try lightingCommand([0x04, 0x13, 0, 0, 0, 0, 0, 0, 0x01])
        usleep(35_000)
        try setFeature(padded(record))
        try lightingCommand([0x04, 0x02])
        try lightingCommand([0x04, 0xF0])
    }

    private func lightingCommand(_ bytes: [UInt8]) throws {
        usleep(35_000)
        try command(bytes)
    }

    private func padded(_ bytes: [UInt8]) -> [UInt8] {
        bytes + [UInt8](repeating: 0, count: 64 - bytes.count)
    }

    private func getFeature() throws -> [UInt8] {
        var report = [UInt8](repeating: 0, count: 64)
        var length = CFIndex(report.count)
        let result = IOHIDDeviceGetReport(device, kIOHIDReportTypeFeature, 0, &report, &length)
        guard result == kIOReturnSuccess else { throw HIDError.io("Feature read", result) }
        return report
    }

    private func setFeatureWhenReady(_ report: [UInt8]) throws {
        for _ in 0..<100 {
            usleep(5_000)
            if (try? setFeature(report)) != nil { return }
            usleep(15_000)
        }
        try setFeature(report)
    }

    private func setFeature(_ report: [UInt8]) throws {
        let result = IOHIDDeviceSetReport(device, kIOHIDReportTypeFeature, 0, report, report.count)
        guard result == kIOReturnSuccess else { throw HIDError.io(String(format: "Feature report %02X %02X", report[0], report[1]), result) }
    }
}

final class DongleKeyboard: LightingKeyboard {
    private let device: IOHIDDevice
    private let reportSize: Int

    init() throws {
        guard let entry = sonixDevices().first(where: { $0.product == dongleProduct && $0.maxOutput == 32 }) else {
            throw HIDError.notFound("ATTACK SHARK X66 2.4G dongle")
        }
        reportSize = entry.maxOutput
        device = try open(entry)
    }

    func setEffect(_ effect: Effect, color: RGB, colorful: Bool, brightness: UInt8, speed: UInt8, direction: Direction) throws {
        try command([0x05, 0x10, 0x00] + lightRecord(effect, color: color, colorful: colorful, brightness: brightness, speed: speed, direction: direction))
    }

    func setUserLight(_ colors: [UInt8: RGB], brightness: UInt8) throws {
        try command([0x05, 0x10, 0x00] + userLightRecord(brightness: brightness))
        let payload = userLightPayload(colors)
        for (index, start) in stride(from: 0, to: payload.count, by: 28).enumerated() {
            let chunk = Array(payload[start..<min(start + 28, payload.count)])
            try command([0x14, UInt8(chunk.count), UInt8(index)] + chunk)
        }
    }

    private func command(_ bytes: [UInt8]) throws {
        var packet = bytes + [UInt8](repeating: 0, count: 32 - bytes.count)
        packet[31] = packet[0..<31].reduce(0, &+)
        let result = IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, 0, packet, packet.count)
        guard result == kIOReturnSuccess else { throw HIDError.io(String(format: "2.4G command %02X", bytes[0]), result) }
        usleep(20_000)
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
