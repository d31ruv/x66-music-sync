// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "x66sync",
    platforms: [.macOS(.v15)],
    targets: [
        .executableTarget(
            name: "x66sync",
            swiftSettings: [.swiftLanguageMode(.v5)],
            linkerSettings: [
                .linkedFramework("IOKit"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("AudioToolbox"),
                .linkedFramework("Accelerate"),
            ]
        )
    ]
)
