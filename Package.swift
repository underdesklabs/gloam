// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Gloam",
    platforms: [.macOS(.v13)],
    targets: [
        // Everything that can run without a UI: the state machine, the schedule, the safety
        // policy, the settings and the real power layer.
        .target(
            name: "GloamCore",
            linkerSettings: [.linkedFramework("IOKit"), .linkedFramework("CoreGraphics")]
        ),
        // The menu bar app: AppKit and SwiftUI only.
        .executableTarget(
            name: "Gloam",
            dependencies: ["GloamCore"],
            linkerSettings: [.linkedFramework("ServiceManagement")]
        ),
        .testTarget(
            name: "GloamCoreTests",
            dependencies: ["GloamCore"]
        ),
    ]
)
