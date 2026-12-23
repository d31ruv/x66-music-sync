import Foundation

enum Connection: String, CaseIterable {
    case auto, usb, dongle
}

struct SyncSettings {
    var rhythm: Rhythm = .rainbow
    var background = "off"
    var backgroundBrightness = 20.0
    var gain: Float = 1
    var fps = 30.0
    var connection: Connection = .auto
    var dongleAmplitude: UInt8 = 100
    var dongleBackground: UInt8 = 0
    var artwork: [RGB] = []

    var backgroundColor: RGB {
        (namedColors[background] ?? .off).scaled(backgroundBrightness / 100)
    }
}

final class SyncEngine {
    var onStatus: (String) -> Void = { print($0) }
    private let lock = NSLock()
    private var _settings: SyncSettings
    private var thread: Thread?

    init(settings: SyncSettings) {
        _settings = settings
    }

    var settings: SyncSettings {
        get { lock.withLock { _settings } }
        set { lock.withLock { _settings = newValue } }
    }

    var isRunning: Bool { thread != nil }

    func start() {
        guard thread == nil else { return }
        let thread = Thread { [weak self] in self?.loop() }
        thread.name = "x66sync"
        self.thread = thread
        thread.start()
    }

    func stop() {
        thread?.cancel()
        thread = nil
    }

    private func loop() {
        var lastStatus = ""
        let report: (String) -> Void = { [weak self] message in
            if message != lastStatus { self?.onStatus(message) }
            lastStatus = message
        }
        while !Thread.current.isCancelled {
            do {
                try sync(report: report)
            } catch {
                report("Waiting: \(error)")
                Thread.sleep(forTimeInterval: 2)
            }
        }
        report("Stopped")
    }

    private func sync(report: (String) -> Void) throws {
        let connection = settings.connection
        var wired: WiredKeyboard?
        var dongle: DongleKeyboard?
        switch connection {
        case .usb: wired = try WiredKeyboard()
        case .dongle: dongle = try DongleKeyboard()
        case .auto:
            wired = try? WiredKeyboard()
            if wired == nil { dongle = try DongleKeyboard() }
        }

        let ring = SampleRing(capacity: 16_384)
        let audio = try SystemAudio(ring: ring)
        let spectrum = try Spectrum(bandCount: 16, sampleRate: audio.sampleRate)
        report("Syncing over \(wired != nil ? "USB" : "2.4G")")

        let start = Date()
        var silentSince: Date?
        var warnedSilent = false
        while !Thread.current.isCancelled {
            let frameStart = Date()
            let settings = settings
            let samples = ring.latest(spectrum.sampleCount)
            if spectrum.isSilent(samples) {
                silentSince = silentSince ?? frameStart
                if !warnedSilent, frameStart.timeIntervalSince(silentSince!) > 5 {
                    report("No system audio: play something, or allow System Audio Recording")
                    warnedSilent = true
                }
            } else if silentSince != nil {
                silentSince = nil
                if warnedSilent { report("Syncing over \(wired != nil ? "USB" : "2.4G")") }
                warnedSilent = false
            }

            let renderer = Renderer(rhythm: settings.rhythm, background: settings.backgroundColor, columns: spectrum.bandCount, palette: settings.artwork)
            let levels = spectrum.levels(from: samples, gain: settings.gain)
            if let wired {
                try wired.sendFrame(renderer.frame(levels: levels, time: frameStart.timeIntervalSince(start)))
            } else if let dongle {
                try dongle.sendMusic(foreMode: settings.rhythm.dongleCode(artwork: settings.artwork), backMode: settings.dongleBackground,
                                     amplitude: settings.dongleAmplitude, heights: renderer.heights(levels: levels))
            }

            let remaining = 1 / max(1, settings.fps) - Date().timeIntervalSince(frameStart)
            if remaining > 0 { usleep(useconds_t(remaining * 1_000_000)) }
        }
        withExtendedLifetime(audio) {}
    }
}
