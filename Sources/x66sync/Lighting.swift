import Foundation

struct Effect: Hashable {
    let mode: UInt8
    let name: String
    let controls: UInt8

    var hasBrightness: Bool { controls & 0x01 != 0 }
    var hasSpeed: Bool { controls & 0x02 != 0 }
    var hasColor: Bool { controls & 0x20 != 0 }
    var directions: [Direction] {
        (controls & 0x04 != 0 ? [.left, .right] : []) + (controls & 0x08 != 0 ? [.up, .down] : [])
    }
}

enum Direction: UInt8, CaseIterable {
    case left, right, up, down

    var title: String {
        switch self {
        case .left: "Left"
        case .right: "Right"
        case .up: "Up"
        case .down: "Down"
        }
    }
}

let effects: [Effect] = [
    Effect(mode: 0x01, name: "Static", controls: 0x31),
    Effect(mode: 0x02, name: "Single On", controls: 0x33),
    Effect(mode: 0x03, name: "Single Off", controls: 0x33),
    Effect(mode: 0x04, name: "Glittering", controls: 0x33),
    Effect(mode: 0x05, name: "Falling", controls: 0x33),
    Effect(mode: 0x06, name: "Colourful", controls: 0x03),
    Effect(mode: 0x07, name: "Breath", controls: 0x33),
    Effect(mode: 0x08, name: "Spectrum", controls: 0x03),
    Effect(mode: 0x09, name: "Outward", controls: 0x33),
    Effect(mode: 0x0A, name: "Scrolling", controls: 0x3B),
    Effect(mode: 0x0B, name: "Rolling", controls: 0x37),
    Effect(mode: 0x0C, name: "Rotating", controls: 0x37),
    Effect(mode: 0x0D, name: "Explode", controls: 0x33),
    Effect(mode: 0x0E, name: "Launch", controls: 0x33),
    Effect(mode: 0x0F, name: "Ripples", controls: 0x33),
    Effect(mode: 0x10, name: "Flowing", controls: 0x37),
    Effect(mode: 0x11, name: "Pulsating", controls: 0x33),
    Effect(mode: 0x12, name: "Tilt", controls: 0x37),
    Effect(mode: 0x13, name: "Shuttle", controls: 0x33),
    Effect(mode: 0x00, name: "LED Off", controls: 0x00),
]

protocol LightingKeyboard: AnyObject {
    func setEffect(_ effect: Effect, color: RGB, colorful: Bool, brightness: UInt8, speed: UInt8, direction: Direction) throws
    func setUserLight(_ colors: [UInt8: RGB], brightness: UInt8) throws
}

func lightRecord(_ effect: Effect, color: RGB, colorful: Bool, brightness: UInt8, speed: UInt8, direction: Direction) -> [UInt8] {
    var record = [UInt8](repeating: 0, count: 16)
    record[0] = effect.mode
    if effect.mode != 0 {
        record.replaceSubrange(1...3, with: [color.r, color.g, color.b])
        record[8] = colorful ? 1 : 0
        record[9] = brightness
        record[10] = speed
        record[11] = direction.rawValue
    }
    record[14] = 0xAA
    record[15] = 0x55
    return record
}

func userLightRecord(brightness: UInt8) -> [UInt8] {
    var record = [UInt8](repeating: 0, count: 16)
    record[0] = 0x80
    record[9] = brightness
    record[14] = 0xAA
    record[15] = 0x55
    return record
}

func userLightPayload(_ colors: [UInt8: RGB]) -> [UInt8] {
    var payload = [UInt8](repeating: 0, count: 576)
    for (light, color) in colors where light > 0 {
        payload.replaceSubrange(Int(light) * 4..<Int(light) * 4 + 4, with: [light, color.r, color.g, color.b])
    }
    payload[574] = 0xAA
    payload[575] = 0x55
    return payload
}

let brightnessLevels: [(value: UInt8, title: String)] = [(0, "Off"), (2, "25%"), (3, "50%"), (4, "75%"), (5, "100%")]

extension RGB {
    func isClose(to other: RGB) -> Bool {
        abs(Int(r) - Int(other.r)) <= 2 && abs(Int(g) - Int(other.g)) <= 2 && abs(Int(b) - Int(other.b)) <= 2
    }

    var hex: String { String(format: "%02X%02X%02X", r, g, b) }

    init?(hex: String) {
        guard hex.count == 6, let value = UInt32(hex, radix: 16) else { return nil }
        self.init(r: UInt8(value >> 16 & 0xFF), g: UInt8(value >> 8 & 0xFF), b: UInt8(value & 0xFF))
    }
}

func encodeColors(_ colors: [UInt8: RGB]) -> [String: String] {
    Dictionary(uniqueKeysWithValues: colors.map { (String($0.key), $0.value.hex) })
}

func writeColorsFile(_ colors: [UInt8: RGB], to url: URL) throws {
    try JSONSerialization.data(withJSONObject: encodeColors(colors), options: [.prettyPrinted, .sortedKeys]).write(to: url)
}

func readColorsFile(_ url: URL) throws -> [UInt8: RGB] {
    decodeColors(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: String] ?? [:])
}

func decodeColors(_ stored: [String: String]) -> [UInt8: RGB] {
    Dictionary(uniqueKeysWithValues: stored.compactMap { key, hex in
        guard let light = UInt8(key), let color = RGB(hex: hex) else { return nil }
        return (light, color)
    })
}
