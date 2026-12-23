import AppKit

final class ArtworkWatcher {
    private let process = Process()
    private var pending = Data()

    init?(onPalette: @escaping ([RGB]) -> Void, onExit: @escaping () -> Void) {
        guard let library = Bundle.main.path(forResource: "now-playing", ofType: "dylib"),
              let script = Bundle.main.path(forResource: "now-playing", ofType: "pl") else { return nil }
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        process.arguments = [script, library]
        process.standardInput = Pipe()
        process.standardOutput = output
        process.terminationHandler = { _ in onExit() }
        output.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let chunk = handle.availableData
            guard let self, !chunk.isEmpty else { handle.readabilityHandler = nil; return }
            pending.append(chunk)
            while let newline = pending.firstIndex(of: 0x0A) {
                let line = pending.subdata(in: pending.startIndex..<newline)
                pending = pending.subdata(in: newline + 1..<pending.endIndex)
                if let artwork = Data(base64Encoded: line) { onPalette(artworkPalette(artwork)) }
            }
        }
        do { try process.run() } catch { return nil }
    }

    func stop() {
        process.terminationHandler = nil
        process.terminate()
    }
}

func coverColor(_ palette: [RGB]) -> RGB {
    palette.first { $0.saturation >= 0.25 } ?? palette.first ?? RGB(r: 255, g: 255, b: 255)
}

func artworkPalette(_ artwork: Data) -> [RGB] {
    let size = 24
    guard let image = NSImage(data: artwork),
          let pixels = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
                                        samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                        bytesPerRow: 0, bitsPerPixel: 0) else { return [] }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: pixels)
    image.draw(in: NSRect(x: 0, y: 0, width: size, height: size))
    NSGraphicsContext.restoreGraphicsState()

    var buckets: [Int: (count: Int, r: Int, g: Int, b: Int)] = [:]
    for x in 0..<size {
        for y in 0..<size {
            guard let color = pixels.colorAt(x: x, y: y) else { continue }
            let r = Int(color.redComponent * 255), g = Int(color.greenComponent * 255), b = Int(color.blueComponent * 255)
            guard max(r, g, b) >= 40 else { continue }
            let key = r / 64 * 16 + g / 64 * 4 + b / 64
            let sum = buckets[key] ?? (0, 0, 0, 0)
            buckets[key] = (sum.count + 1, sum.r + r, sum.g + g, sum.b + b)
        }
    }
    var palette: [RGB] = []
    for sum in buckets.values.sorted(by: { $0.count > $1.count }) where palette.count < 4 {
        let peak = max(sum.r, sum.g, sum.b)
        let color = RGB(r: UInt8(sum.r * 255 / peak), g: UInt8(sum.g * 255 / peak), b: UInt8(sum.b * 255 / peak))
        if !palette.contains(color) { palette.append(color) }
    }
    return palette
}
