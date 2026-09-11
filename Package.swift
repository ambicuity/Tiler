// swift-tools-version:6.2
import PackageDescription

let package = Package(
    name: "Tiler",
    platforms: [.macOS(.v26)],
    products: [
        .executable(name: "Tiler", targets: ["Tiler"]),
        .library(name: "TilerKit", targets: ["TilerKit"]),
    ],
    targets: [
        // Pure engine: geometry, snapping, layouts, rules, shortcuts, commands, persistence.
        // No AppKit, no Accessibility — everything here is unit tested.
        .target(
            name: "TilerKit",
            path: "TilerKit"
        ),
        // The native app: AppKit/SwiftUI UI, Accessibility window engine, hotkeys.
        .executableTarget(
            name: "Tiler",
            dependencies: ["TilerKit"],
            path: "Tiler",
            exclude: ["Resources/Info.plist", "Resources/Tiler.entitlements"],
            linkerSettings: [
                .linkedFramework("Carbon"),
                .linkedFramework("ServiceManagement"),
            ]
        ),
        .testTarget(
            name: "TilerKitTests",
            dependencies: ["TilerKit"],
            path: "Tests/TilerKitTests"
        ),
    ],
    swiftLanguageModes: [.v6]
)
