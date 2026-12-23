import Foundation

final class SyncModel: ObservableObject {
    @Published private(set) var status = "Starting…"
    @Published private(set) var isRunning = false
    @Published var rhythm: Rhythm {
        didSet {
            update { $0.rhythm = rhythm }
            defaults.set(rhythm.rawValue, forKey: "rhythm")
            watchArtwork()
        }
    }
    @Published var background: String { didSet { update { $0.background = background }; defaults.set(background, forKey: "background") } }
    @Published var backgroundBrightness: Double { didSet { update { $0.backgroundBrightness = backgroundBrightness }; defaults.set(backgroundBrightness, forKey: "backgroundBrightness") } }
    @Published var gain: Double { didSet { update { $0.gain = Float(gain) }; defaults.set(gain, forKey: "gain") } }
    @Published var connection: Connection {
        didSet {
            update { $0.connection = connection }
            defaults.set(connection.rawValue, forKey: "connection")
            if isRunning { restart() }
        }
    }

    static let backgrounds = ["off", "white", "red", "orange", "yellow", "green", "cyan", "blue", "purple"]

    private let defaults = UserDefaults.standard
    private let engine: SyncEngine
    private var artworkWatcher: ArtworkWatcher?

    init() {
        let defaults = UserDefaults.standard
        var settings = SyncSettings()
        settings.rhythm = Rhythm(rawValue: defaults.string(forKey: "rhythm") ?? "") ?? settings.rhythm
        settings.background = defaults.string(forKey: "background") ?? settings.background
        settings.backgroundBrightness = defaults.object(forKey: "backgroundBrightness") as? Double ?? settings.backgroundBrightness
        settings.gain = Float(defaults.object(forKey: "gain") as? Double ?? Double(settings.gain))
        settings.connection = Connection(rawValue: defaults.string(forKey: "connection") ?? "") ?? settings.connection

        rhythm = settings.rhythm
        background = settings.background
        backgroundBrightness = settings.backgroundBrightness
        gain = Double(settings.gain)
        connection = settings.connection
        engine = SyncEngine(settings: settings)
        engine.onStatus = { [weak self] message in
            DispatchQueue.main.async { self?.status = message }
        }
        watchArtwork()
    }

    var wasRunningAtQuit: Bool { defaults.object(forKey: "musicSyncOn") as? Bool ?? true }

    func start() {
        engine.start()
        isRunning = true
        defaults.set(true, forKey: "musicSyncOn")
    }

    func stop() {
        engine.stop()
        isRunning = false
        defaults.set(false, forKey: "musicSyncOn")
    }

    func toggle() {
        isRunning ? stop() : start()
    }

    private func restart() {
        stop()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { self.start() }
    }

    private func watchArtwork() {
        guard rhythm == .artwork else {
            artworkWatcher?.stop()
            artworkWatcher = nil
            return
        }
        guard artworkWatcher == nil else { return }
        artworkWatcher = ArtworkWatcher(
            onPalette: { [weak self] palette in
                DispatchQueue.main.async { self?.update { $0.artwork = palette } }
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

    private func update(_ change: (inout SyncSettings) -> Void) {
        var settings = engine.settings
        change(&settings)
        engine.settings = settings
    }
}

extension Rhythm {
    var title: String {
        switch self {
        case .greenYellowRed: "Green / Yellow / Red"
        case .rainbow: "Rainbow"
        case .reverseRainbow: "Reverse Rainbow"
        case .gradient: "Gradient"
        case .cycle: "Spectrum Cycle (red over 2.4G)"
        case .artwork: "Album Artwork"
        case .white: "White"
        }
    }
}

extension Connection {
    var title: String {
        switch self {
        case .auto: "Auto (USB first)"
        case .usb: "USB cable"
        case .dongle: "2.4G dongle"
        }
    }
}
