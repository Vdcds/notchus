// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Notchus",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .executable(name: "Notchus", targets: ["Notchus"])
    ],
    targets: [
        .executableTarget(
            name: "Notchus",
            path: "Sources/Notchus",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ],
            linkerSettings: [
                .linkedLibrary("sqlite3"),
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("AudioToolbox"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("Carbon"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("Speech"),
                .linkedFramework("EventKit"),
                .linkedFramework("PDFKit"),
                .linkedFramework("Vision"),
                .linkedFramework("CoreImage"),
                .linkedFramework("ImageIO")
            ]
        )
    ]
)
