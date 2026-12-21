import AppKit
import Foundation

let usage = """
x66sync: music sync for the ATTACK SHARK X66 on macOS

  x66sync                       start the menu bar app
  x66sync probe                 list the keyboard's HID interfaces
  x66sync test [color]          stream one color to every key for 20 s over USB (default: rainbow)
  x66sync run [options]         sync the keyboard to the Mac's audio from the terminal
  x66sync colors read <file>    save the colors the keys show right now (USB)
  x66sync colors write <file>   switch to user lighting with the per-key colors in <file> (USB)
  x66sync effect <name> [--color RRGGBB] [--colorful] [--brightness 0-5] [--speed 0-5] [--direction left|right|up|down]

run options:
  --link \(Connection.allCases.map(\.rawValue).joined(separator: "|"))        connection to use (default: auto, USB first)
  --rhythm \(Rhythm.allCases.map(\.rawValue).joined(separator: "|"))
                                bar colors (default: rainbow)
  --background <color>          \(namedColors.keys.sorted().joined(separator: "|")) (default: off)
  --background-brightness 0-100 (default: 20)
  --gain <number>               sensitivity, 1.0 = normal (default: 1.0)
  --fps <number>                frame rate (default: 30)
  --amplitude <0-255>           2.4G only: amplitude byte sent to the dongle (default: 100)
  --back-code <0-255>           2.4G only: background byte sent to the dongle (default: 0)
"""

struct UsageError: Error, CustomStringConvertible {
    let argument: String
    init(_ argument: String) { self.argument = argument }
    var description: String { "Invalid argument: \(argument)\n\n\(usage)" }
}

func parseRunSettings(_ arguments: ArraySlice<String>) throws -> SyncSettings {
    var settings = SyncSettings()
    var iterator = arguments.makeIterator()
    while let flag = iterator.next() {
        guard flag.hasPrefix("--"), let value = iterator.next() else { throw UsageError(flag) }
        let number = Double(value)
        switch (flag, number) {
        case ("--link", _) where Connection(rawValue: value) != nil: settings.connection = Connection(rawValue: value)!
        case ("--rhythm", _) where Rhythm(rawValue: value) != nil: settings.rhythm = Rhythm(rawValue: value)!
        case ("--background", _) where namedColors[value] != nil: settings.background = value
        case ("--background-brightness", let n?): settings.backgroundBrightness = n
        case ("--gain", let n?): settings.gain = Float(n)
        case ("--fps", let n?): settings.fps = n
        case ("--amplitude", let n?): settings.dongleAmplitude = UInt8(clamping: Int(n))
        case ("--back-code", let n?): settings.dongleBackground = UInt8(clamping: Int(n))
        default: throw UsageError("\(flag) \(value)")
        }
    }
    return settings
}

func probe() {
    let devices = sonixDevices()
    if devices.isEmpty { print("No ATTACK SHARK X66 (VID 0C45) devices found.") }
    for d in devices {
        print(String(format: "PID %04X  usage %04X/%02X  feature %3d  output %3d  input %3d  location %08X",
                     d.product, d.usagePage, d.usage, d.maxFeature, d.maxOutput, d.maxInput, d.location))
    }
}

func testDongle() throws {
    let dongle = try DongleKeyboard()
    let start = Date()
    while Date().timeIntervalSince(start) < 20 {
        let t = Date().timeIntervalSince(start) * 4
        let heights = (0..<21).map { UInt8((3 + 3 * sin(t + Double($0) * 0.5)).rounded()) }
        try dongle.sendMusic(foreMode: 2, backMode: 0, amplitude: 3, heights: heights)
        usleep(33_000)
    }
    print("Streamed a moving bar pattern through the 2.4G dongle for 20 seconds.")
}

func test(_ colorName: String?) throws {
    guard let keyboard = try? WiredKeyboard() else { return try testDongle() }
    let renderer = Renderer(rhythm: .rainbow, background: .off, columns: 16)
    let frame = x66Keys.map { key -> (light: UInt8, color: RGB) in
        if let colorName, let color = namedColors[colorName] { return (key.light, color) }
        return (key.light, .hue(Double(renderer.column(of: key)) / 16 * 0.85))
    }
    let until = Date().addingTimeInterval(20)
    while Date() < until {
        try keyboard.sendFrame(frame)
        usleep(50_000)
    }
    print("Streamed a test pattern to \(x66Keys.count) keys for 20 seconds.")
}

func colors(_ arguments: ArraySlice<String>) throws {
    guard let action = arguments.first, let path = arguments.dropFirst().first else { throw UsageError("colors") }
    let url = URL(fileURLWithPath: path)
    let keyboard = try WiredKeyboard()
    switch action {
    case "read":
        let colors = try keyboard.readColors()
        try writeColorsFile(colors, to: url)
        for key in x66Keys { print(key.name, colors[key.light]!.hex) }
        print("Saved \(colors.count) key colors to \(path)")
    case "write":
        let colors = try readColorsFile(url)
        try keyboard.setUserLight(colors, brightness: 5)
        print("Wrote \(colors.count) key colors as user lighting")
    default: throw UsageError(action)
    }
}

func effect(_ arguments: ArraySlice<String>) throws {
    guard let name = arguments.first,
          let effect = effects.first(where: { $0.name.lowercased().replacingOccurrences(of: " ", with: "") == name.lowercased() })
    else { throw UsageError("effect \(arguments.first ?? "")") }
    var color = RGB(r: 255, g: 0, b: 0)
    var colorful = false
    var brightness: UInt8 = 5
    var speed: UInt8 = 3
    var direction = Direction.left
    var iterator = arguments.dropFirst().makeIterator()
    while let flag = iterator.next() {
        if flag == "--colorful" { colorful = true; continue }
        guard let value = iterator.next() else { throw UsageError(flag) }
        switch flag {
        case "--color": color = try RGB(hex: value) ?? { throw UsageError(value) }()
        case "--brightness": brightness = UInt8(clamping: Int(value) ?? 5)
        case "--speed": speed = UInt8(clamping: Int(value) ?? 3)
        case "--direction": direction = try Direction.allCases.first { $0.title.lowercased() == value } ?? { throw UsageError(value) }()
        default: throw UsageError(flag)
        }
    }
    try WiredKeyboard().setEffect(effect, color: color, colorful: colorful, brightness: brightness, speed: speed, direction: direction)
    print("Set \(effect.name)")
}

func runInTerminal(_ settings: SyncSettings) -> Never {
    let engine = SyncEngine(settings: settings)
    engine.onStatus = { message in
        print(message)
        if message == "Stopped" { exit(0) }
    }
    signal(SIGINT, SIG_IGN)
    let interrupt = DispatchSource.makeSignalSource(signal: SIGINT, queue: .main)
    interrupt.setEventHandler { engine.stop() }
    interrupt.resume()
    engine.start()
    dispatchMain()
}

let arguments = CommandLine.arguments.dropFirst().filter { !$0.hasPrefix("-psn_") }
do {
    switch arguments.first {
    case nil:
        let app = NSApplication.shared
        let delegate = MenuBarApp()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    case "probe": probe()
    case "test": try test(arguments.dropFirst().first)
    case "run": runInTerminal(try parseRunSettings(arguments.dropFirst()))
    case "colors": try colors(arguments.dropFirst())
    case "effect": try effect(arguments.dropFirst())
    default: print(usage)
    }
} catch {
    FileHandle.standardError.write(Data("error: \(error)\n".utf8))
    exit(1)
}
