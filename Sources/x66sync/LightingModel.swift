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
    @Published private(set) var liveColors: [UInt8: RGB] = [:]
    @Published private(set) var savedLayouts: [String: [UInt8: RGB]]
    @Published var selectedLayout: String? {
        didSet {
            if let selectedLayout, let colors = savedLayouts[selectedLayout] { userColors = colors }
        }
    }
    @Published private(set) var appliedChoice: LightingChoice
    private var appliedUserColors: [UInt8: RGB]

    private let sync: SyncModel
    private var liveTimer: Timer?
    private var isReadingLive = false
    private var keyboard: WiredKeyboard?
    private let defaults = UserDefaults.standard
    private let queue = DispatchQueue(label: "x66sync.lighting")
    private let layoutsFile = URL.applicationSupportDirectory.appending(path: "X66 Music Sync/user-lighting.json")

    var effect: Effect? {
        guard case .effect(let mode) = choice else { return nil }
        return effects.first { $0.mode == mode }
    }

    var hasUnappliedEdits: Bool { effect == nil && userColors != appliedUserColors }

    var previewColors: [UInt8: RGB] {
        hasUnappliedEdits || liveColors.isEmpty ? userColors : liveColors
    }

    init(sync: SyncModel) {
        self.sync = sync
        let mode = defaults.object(forKey: "lighting.mode") as? Int
        let stored: LightingChoice = mode.map { .effect(UInt8($0)) } ?? .user
        choice = stored
        appliedChoice = stored
        color = RGB(hex: defaults.string(forKey: "lighting.color") ?? "") ?? RGB(r: 255, g: 0, b: 0)
        colorful = defaults.object(forKey: "lighting.colorful") as? Bool ?? false
        brightness = defaults.object(forKey: "lighting.brightness") as? Double ?? 5
        speed = defaults.object(forKey: "lighting.speed") as? Double ?? 3
        direction = Direction(rawValue: UInt8(defaults.integer(forKey: "lighting.direction"))) ?? .left
        let storedColors = decodeColors(defaults.dictionary(forKey: "lighting.userColors") as? [String: String] ?? [:])
        userColors = storedColors
        appliedUserColors = storedColors
        let storedLayouts = (try? JSONSerialization.jsonObject(with: Data(contentsOf: layoutsFile))) as? [String: [String: String]] ?? [:]
        savedLayouts = storedLayouts.mapValues(decodeColors)
    }

    func startLiveView() {
        liveTimer?.invalidate()
        liveTimer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in self?.readLive() }
    }

    func stopLiveView() {
        liveTimer?.invalidate()
        liveTimer = nil
    }

    private func readLive() {
        guard !isBusy, !isReadingLive, !sync.isRunning else { return }
        isReadingLive = true
        queue.async {
            let colors = try? self.connectedKeyboard().readColors()
            if colors == nil { self.keyboard = nil }
            DispatchQueue.main.async {
                if let colors { self.liveColors = colors }
                self.isReadingLive = false
            }
        }
    }

    private func connectedKeyboard() throws -> WiredKeyboard {
        if let keyboard { return keyboard }
        let opened = try WiredKeyboard()
        keyboard = opened
        return opened
    }

    func paint(_ key: Key) {
        userColors[key.light] = brush
    }

    func fillAll() {
        for key in x66Keys { userColors[key.light] = brush }
    }

    func saveLayout(named name: String) {
        savedLayouts[name] = userColors
        storeLayouts()
        selectedLayout = name
        status = "Saved \"\(name)\""
    }

    func deleteSelectedLayout() {
        guard let name = selectedLayout else { return }
        savedLayouts[name] = nil
        selectedLayout = nil
        storeLayouts()
        status = "Deleted \"\(name)\""
    }

    func exportLayout(to url: URL) {
        do {
            try writeColorsFile(userColors, to: url)
            status = "Exported to \(url.lastPathComponent)"
        } catch {
            status = "Could not export: \(error.localizedDescription)"
        }
    }

    func importLayout(from url: URL) {
        guard let colors = try? readColorsFile(url), !colors.isEmpty else {
            status = "\(url.lastPathComponent) has no key colors"
            return
        }
        let base = url.deletingPathExtension().lastPathComponent
        var name = base
        var number = 2
        while savedLayouts[name] != nil {
            name = "\(base) \(number)"
            number += 1
        }
        userColors = colors
        saveLayout(named: name)
        status = "Imported \"\(name)\". Click Apply to write it to the keyboard."
    }

    private func storeLayouts() {
        do {
            try FileManager.default.createDirectory(at: layoutsFile.deletingLastPathComponent(), withIntermediateDirectories: true)
            let stored = savedLayouts.mapValues(encodeColors)
            try JSONSerialization.data(withJSONObject: stored, options: [.prettyPrinted, .sortedKeys]).write(to: layoutsFile)
        } catch {
            status = "Could not save layouts: \(error.localizedDescription)"
        }
    }

    func readFromKeyboard(then completion: (() -> Void)? = nil) {
        run("Reading key colors…", then: completion) { keyboard in
            let colors = try keyboard.readColors()
            DispatchQueue.main.async {
                self.userColors = colors
                self.appliedUserColors = colors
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
        appliedChoice = choice
        if effect == nil { appliedUserColors = userColors }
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
                result = try work(self.connectedKeyboard())
            } catch {
                self.keyboard = nil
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
