import Foundation

struct RGB: Equatable {
    var r: UInt8, g: UInt8, b: UInt8

    static let off = RGB(r: 0, g: 0, b: 0)

    static func hue(_ h: Double) -> RGB {
        let h6 = (h.truncatingRemainder(dividingBy: 1) + 1).truncatingRemainder(dividingBy: 1) * 6
        let x = 1 - abs(h6.truncatingRemainder(dividingBy: 2) - 1)
        let (r, g, b): (Double, Double, Double) = switch Int(h6) {
        case 0: (1, x, 0)
        case 1: (x, 1, 0)
        case 2: (0, 1, x)
        case 3: (0, x, 1)
        case 4: (x, 0, 1)
        default: (1, 0, x)
        }
        return RGB(r: UInt8(r * 255), g: UInt8(g * 255), b: UInt8(b * 255))
    }

    func scaled(_ factor: Double) -> RGB {
        let f = max(0, min(1, factor))
        return RGB(r: UInt8(Double(r) * f), g: UInt8(Double(g) * f), b: UInt8(Double(b) * f))
    }
}

enum Rhythm: String, CaseIterable {
    case greenYellowRed = "gyr", rainbow, reverseRainbow = "reverse-rainbow", gradient, cycle, white

    var dongleCode: UInt8 {
        switch self {
        case .greenYellowRed: 1
        case .rainbow: 2
        case .reverseRainbow: 3
        case .gradient: 4
        case .cycle: 5
        case .white: 6
        }
    }
}

let namedColors: [String: RGB] = [
    "off": .off,
    "red": RGB(r: 255, g: 0, b: 0),
    "orange": RGB(r: 255, g: 96, b: 0),
    "yellow": RGB(r: 255, g: 200, b: 0),
    "green": RGB(r: 0, g: 255, b: 0),
    "cyan": RGB(r: 0, g: 255, b: 255),
    "blue": RGB(r: 0, g: 0, b: 255),
    "purple": RGB(r: 160, g: 0, b: 255),
    "white": RGB(r: 255, g: 255, b: 255),
]

struct Renderer {
    let rhythm: Rhythm
    let background: RGB
    let columns: Int
    private let levelRows = [5: 1, 3: 2, 2: 3, 1: 4, 0: 5]
    private let left = 26.0, right = 768.0

    init(rhythm: Rhythm, background: RGB, columns: Int) {
        self.rhythm = rhythm
        self.background = background
        self.columns = columns
    }

    func column(of key: Key) -> Int {
        min(columns - 1, max(0, Int((key.centerX - left) / (right - left) * Double(columns))))
    }

    func frame(levels: [Float], time: Double) -> [(light: UInt8, color: RGB)] {
        x66Keys.map { key in
            let column = column(of: key)
            let height = Double(levels[column]) * 5
            let level = levelRows[key.row] ?? 1
            let fill = height - Double(level - 1)
            guard fill > 0 else { return (key.light, background) }
            return (key.light, color(column: column, level: level, time: time).scaled(0.35 + 0.65 * min(1, fill)))
        }
    }

    func heights(levels: [Float]) -> [UInt8] {
        levels.map { UInt8(min(6, max(0, ($0 * 6).rounded()))) }
    }

    private func color(column: Int, level: Int, time: Double) -> RGB {
        let across = Double(column) / Double(columns)
        switch rhythm {
        case .greenYellowRed: return level <= 2 ? namedColors["green"]! : level <= 4 ? namedColors["yellow"]! : namedColors["red"]!
        case .rainbow: return .hue(across * 0.85)
        case .reverseRainbow: return .hue((1 - across) * 0.85)
        case .gradient: return .hue(0.66 - Double(level - 1) / 4 * 0.66)
        case .cycle: return .hue(time * 0.1 + across * 0.3)
        case .white: return namedColors["white"]!
        }
    }
}
