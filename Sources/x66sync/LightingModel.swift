import SwiftUI

enum LightingChoice: Hashable {
    case user
    case effect(UInt8)
}

final class LightingModel: ObservableObject {
    @Published var choice: LightingChoice
    @Published var color: RGB
    @Published var colorful: Bool
    @Published var brightness: Double
    @Published var speed: Double
    @Published var direction: Direction
    @Published var userColors: [UInt8: RGB]
    @Published var brush = RGB(r: 255, g: 255, b: 255)
    @Published private(set) var status = ""
    @Published private(set) var isBusy = false

    private let sync: SyncModel
    private let defaults = UserDefaults.standard
    private let queue = DispatchQueue(label: "x66sync.lighting")

    var effect: Effect? {
        guard case .effect(let mode) = choice else { return nil }
        return effects.first { $0.mode == mode }
    }

    var previewColors: [UInt8: RGB] {
        guard let effect else { return userColors }
        let level = effect.hasBrightness ? 0.25 + 0.75 * brightness / 5 : 1
        return Dictionary(uniqueKeysWithValues: x66Keys.map { key in
            let base: RGB = if effect.mode == 0 {
                .off
            } else if !effect.hasColor || colorful {
                .hue(key.centerX / 800 * 0.85)
            } else {
                color
            }
            return (key.light, base.scaled(level))
        })
    }

    init(sync: SyncModel) {
        self.sync = sync
        let mode = defaults.object(forKey: "lighting.mode") as? Int
        choice = mode.map { .effect(UInt8($0)) } ?? .user
        color = RGB(hex: defaults.string(forKey: "lighting.color") ?? "") ?? RGB(r: 255, g: 0, b: 0)
        colorful = defaults.object(forKey: "lighting.colorful") as? Bool ?? false
        brightness = defaults.object(forKey: "lighting.brightness") as? Double ?? 5
        speed = defaults.object(forKey: "lighting.speed") as? Double ?? 3
        direction = Direction(rawValue: UInt8(defaults.integer(forKey: "lighting.direction"))) ?? .left
        userColors = decodeColors(defaults.dictionary(forKey: "lighting.userColors") as? [String: String] ?? [:])
    }

    func paint(_ key: Key) {
        userColors[key.light] = brush
    }

    func fillAll() {
        for key in x66Keys { userColors[key.light] = brush }
    }

    func readFromKeyboard(then completion: (() -> Void)? = nil) {
        run("Reading key colors…", then: completion) { keyboard in
            let colors = try keyboard.readColors()
            DispatchQueue.main.async {
                self.userColors = colors
                self.choice = .user
            }
            return "Read the colors the keys show right now"
        }
    }

    func apply() {
        let choice = choice, effect = effect, userColors = userColors
        let color = color, colorful = colorful, direction = direction
        let brightness = UInt8(brightness.rounded()), speed = UInt8(speed.rounded())
        save()
        run("Writing to the keyboard…") { keyboard in
            if let effect {
                try keyboard.setEffect(effect, color: color, colorful: colorful, brightness: brightness, speed: speed, direction: direction)
                return "\(effect.name) saved to the keyboard"
            }
            guard choice == .user, !userColors.isEmpty else { return "Nothing to write: paint some keys first" }
            for _ in 0..<3 {
                try keyboard.setUserLight(userColors, brightness: 5)
                usleep(200_000)
                let shown = try keyboard.readColors()
                if x66Keys.allSatisfy({ shown[$0.light, default: .off].isClose(to: userColors[$0.light, default: .off]) }) {
                    return "User lighting saved to the keyboard"
                }
            }
            return "The keyboard did not take every key color. Try Apply again."
        }
    }

    private func run(_ message: String, then completion: (() -> Void)? = nil, _ work: @escaping (WiredKeyboard) throws -> String) {
        let wasSyncing = sync.isRunning
        if wasSyncing { sync.stop() }
        isBusy = true
        status = message
        queue.asyncAfter(deadline: .now() + (wasSyncing ? 0.5 : 0)) {
            let result: String
            do {
                result = try work(WiredKeyboard())
            } catch {
                result = "\(error)"
            }
            DispatchQueue.main.async {
                self.status = result
                self.isBusy = false
                completion?()
            }
        }
    }

    private func save() {
        if case .effect(let mode) = choice {
            defaults.set(Int(mode), forKey: "lighting.mode")
        } else {
            defaults.removeObject(forKey: "lighting.mode")
        }
        defaults.set(color.hex, forKey: "lighting.color")
        defaults.set(colorful, forKey: "lighting.colorful")
        defaults.set(brightness, forKey: "lighting.brightness")
        defaults.set(speed, forKey: "lighting.speed")
        defaults.set(Int(direction.rawValue), forKey: "lighting.direction")
        defaults.set(encodeColors(userColors), forKey: "lighting.userColors")
    }
}
