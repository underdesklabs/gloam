// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "LidAwake",
    platforms: [.macOS(.v13)],
    targets: [
        // Everything that can run without a UI: the state machine, the schedule, the safety
        // policy, the settings and the real power layer.
        .target(
            name: "LidAwakeCore",
            linkerSettings: [.linkedFramework("IOKit")]
        ),
        // The menu bar app: AppKit and SwiftUI only.
        .executableTarget(
            name: "LidAwake",
            dependencies: ["LidAwakeCore"],
            linkerSettings: [.linkedFramework("ServiceManagement")]
        ),
        .testTarget(
            name: "LidAwakeCoreTests",
            dependencies: ["LidAwakeCore"]
        ),
    ]
)
