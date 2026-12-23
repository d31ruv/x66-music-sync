import SwiftUI

enum LightingChoice: Hashable {
    case user
    case effect(UInt8)
    case artwork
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
    @Published private(set) var coverPalette: [RGB] = []
    private var appliedUserColors: [UInt8: RGB]

    private let sync: SyncModel
    private var liveTimer: Timer?
    private var isReadingLive = false
    private var keyboard: LightingKeyboard?
    private var artworkWatcher: ArtworkWatcher?
    private let defaults = UserDefaults.standard
    private let queue = DispatchQueue(label: "x66sync.lighting")
    private let layoutsFile = URL.applicationSupportDirectory.appending(path: "X66 Music Sync/user-lighting.json")

    var effect: Effect? {
        guard case .effect(let mode) = choice else { return nil }
        return effects.first { $0.mode == mode }
    }

    var hasUnappliedEdits: Bool { choice == .user && userColors != appliedUserColors }

    var previewColors: [UInt8: RGB] {
        if !liveColors.isEmpty && !hasUnappliedEdits { return liveColors }
        if choice == .artwork {
            let cover = coverColor(coverPalette).scaled(0.25 + 0.75 * brightness / 5)
            return Dictionary(uniqueKeysWithValues: x66Keys.map { ($0.light, cover) })
        }
        guard let effect else { return userColors }
        let level = 0.25 + 0.75 * brightness / 5
        return Dictionary(uniqueKeysWithValues: x66Keys.map { key in
            let base: RGB = effect.mode == 0 ? .off : !effect.hasColor || colorful ? .hue(key.centerX / 800 * 0.85) : color
            return (key.light, base.scaled(level))
        })
    }

    init(sync: SyncModel) {
        self.sync = sync
        let mode = defaults.object(forKey: "lighting.mode") as? Int
        let stored: LightingChoice = switch mode {
        case nil: .user
        case -1: .artwork
        case let mode?: .effect(UInt8(mode))
        }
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
        if stored == .artwork { followArtwork() }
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
            let wired = (try? self.connectedKeyboard()) as? WiredKeyboard
            let colors = try? wired?.readColors()
            if wired != nil && colors == nil { self.keyboard = nil }
            DispatchQueue.main.async {
                self.liveColors = colors ?? (wired == nil ? [:] : self.liveColors)
                self.isReadingLive = false
            }
        }
    }

    private func connectedKeyboard() throws -> LightingKeyboard {
        if let keyboard { return keyboard }
        let opened: LightingKeyboard = if let wired = try? WiredKeyboard() { wired } else { try DongleKeyboard() }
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
            guard let wired = keyboard as? WiredKeyboard else { return "Reading key colors needs the USB cable" }
            let colors = try wired.readColors()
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
        if choice == .user { appliedUserColors = userColors }
        guard choice != .artwork else {
            followArtwork()
            if !coverPalette.isEmpty { showArtwork(coverPalette) }
            return
        }
        stopFollowingArtwork()
        run("Writing to the keyboard…") { keyboard in
            if let effect {
                try keyboard.setEffect(effect, color: color, colorful: colorful, brightness: brightness, speed: speed, direction: direction)
                return "\(effect.name) saved to the keyboard"
            }
            guard choice == .user, !userColors.isEmpty else { return "Nothing to write: paint some keys first" }
            guard let wired = keyboard as? WiredKeyboard else {
                try keyboard.setUserLight(userColors, brightness: 5)
                return "User lighting saved to the keyboard"
            }
            for _ in 0..<3 {
                try wired.setUserLight(userColors, brightness: 5)
                usleep(200_000)
                let shown = try wired.readColors()
                if x66Keys.allSatisfy({ shown[$0.light, default: .off].isClose(to: userColors[$0.light, default: .off]) }) {
                    return "User lighting saved to the keyboard"
                }
            }
            return "The keyboard did not take every key color. Try Apply again."
        }
    }

    private func followArtwork() {
        status = "Following the artwork of what's playing"
        guard artworkWatcher == nil else { return }
        artworkWatcher = ArtworkWatcher(
            onPalette: { [weak self] palette in
                DispatchQueue.main.async { self?.showArtwork(palette) }
            },
            onExit: { [weak self] in
                DispatchQueue.main.async {
                    self?.artworkWatcher = nil
                    self?.status = "Album artwork unavailable: macOS did not share Now Playing"
                }
            }
        )
        if artworkWatcher == nil { status = "Album artwork needs the app (its Now Playing helper is missing)" }
    }

    private func stopFollowingArtwork() {
        artworkWatcher?.stop()
        artworkWatcher = nil
    }

    private func showArtwork(_ palette: [RGB]) {
        coverPalette = palette
        guard appliedChoice == .artwork, !sync.isRunning, let staticEffect = effects.first(where: { $0.mode == 1 }) else { return }
        let cover = coverColor(palette)
        let brightness = UInt8(brightness.rounded())
        run("Matching the cover…") { keyboard in
            try keyboard.setEffect(staticEffect, color: cover, colorful: false, brightness: brightness, speed: 0, direction: .left)
            return "Showing the cover color \(cover.hex)"
        }
    }

    private func run(_ message: String, then completion: (() -> Void)? = nil, _ work: @escaping (LightingKeyboard) throws -> String) {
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
        switch choice {
        case .user: defaults.removeObject(forKey: "lighting.mode")
        case .effect(let mode): defaults.set(Int(mode), forKey: "lighting.mode")
        case .artwork: defaults.set(-1, forKey: "lighting.mode")
        }
        defaults.set(color.hex, forKey: "lighting.color")
        defaults.set(colorful, forKey: "lighting.colorful")
        defaults.set(brightness, forKey: "lighting.brightness")
        defaults.set(speed, forKey: "lighting.speed")
        defaults.set(Int(direction.rawValue), forKey: "lighting.direction")
        defaults.set(encodeColors(userColors), forKey: "lighting.userColors")
    }
}
