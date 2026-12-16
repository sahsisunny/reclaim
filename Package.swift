// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Reclaim",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .library(name: "PlatformAbstraction", targets: ["PlatformAbstraction"]),
        .library(name: "ScannerCore", targets: ["ScannerCore"]),
        .library(name: "RulesEngine", targets: ["RulesEngine"]),
        .library(name: "CleanupPlanner", targets: ["CleanupPlanner"]),
        .library(name: "Snapshots", targets: ["Snapshots"]),
        .library(name: "SiftPlatformMacOS", targets: ["SiftPlatformMacOS"]),
        .library(name: "SiftWidget", targets: ["SiftWidget"]),
        .executable(name: "Reclaim", targets: ["SiftApp"]),
        .executable(name: "ReclaimHelper", targets: ["SiftHelper"]),
        .executable(name: "reclaim-bench", targets: ["SiftCLI"])
    ],
    targets: [
        // Pure Swift (Foundation-only) core modules — designed to compile on macOS and Linux
        .target(
            name: "PlatformAbstraction",
            path: "Sources/PlatformAbstraction",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .target(
            name: "ScannerCore",
            dependencies: ["PlatformAbstraction"],
            path: "Sources/ScannerCore",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .target(
            name: "RulesEngine",
            dependencies: ["PlatformAbstraction", "ScannerCore"],
            path: "Sources/RulesEngine",
            resources: [
                .process("Resources")
            ],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .target(
            name: "CleanupPlanner",
            dependencies: ["PlatformAbstraction", "ScannerCore", "RulesEngine"],
            path: "Sources/CleanupPlanner",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .target(
            name: "Snapshots",
            dependencies: ["ScannerCore"],
            path: "Sources/Snapshots",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),

        // macOS Platform Implementations (APFS, getattrlistbulk, NSWorkspace, FDA, tmutil)
        .target(
            name: "SiftPlatformMacOS",
            dependencies: ["PlatformAbstraction"],
            path: "Sources/SiftPlatformMacOS",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),

        // WidgetKit Desktop / Notification Center Storage Widget
        .target(
            name: "SiftWidget",
            dependencies: ["PlatformAbstraction", "SiftPlatformMacOS"],
            path: "Sources/SiftWidget",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),

        // Privileged XPC LaunchDaemon Helper (optional, opt-in via SMAppService)
        .executableTarget(
            name: "SiftHelper",
            path: "Sources/SiftHelper",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),

        // Linux Platform Implementations (POSIX/inotify/freedesktop Trash; stubbed on macOS)
        .target(
            name: "SiftPlatformLinux",
            dependencies: ["PlatformAbstraction"],
            path: "Sources/SiftPlatformLinux",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),

        // macOS Native Application (SwiftUI + AppKit)
        .executableTarget(
            name: "SiftApp",
            dependencies: [
                "PlatformAbstraction",
                "ScannerCore",
                "RulesEngine",
                "CleanupPlanner",
                "Snapshots",
                "SiftPlatformMacOS"
            ],
            path: "Sources/SiftApp",
            resources: [
                .process("Resources")
            ],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),

        // CLI Benchmark & Diagnostics Tool (M0 spike / CI perf checks)
        .executableTarget(
            name: "SiftCLI",
            dependencies: [
                "PlatformAbstraction",
                "ScannerCore",
                "RulesEngine",
                "CleanupPlanner",
                "Snapshots",
                "SiftPlatformMacOS"
            ],
            path: "Sources/SiftCLI",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),

        // Tests
        .testTarget(
            name: "ScannerCoreTests",
            dependencies: ["PlatformAbstraction", "ScannerCore"],
            path: "Tests/ScannerCoreTests",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "RulesEngineTests",
            dependencies: ["PlatformAbstraction", "ScannerCore", "RulesEngine"],
            path: "Tests/RulesEngineTests",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "CleanupPlannerTests",
            dependencies: ["PlatformAbstraction", "ScannerCore", "RulesEngine", "CleanupPlanner"],
            path: "Tests/CleanupPlannerTests",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "SnapshotsTests",
            dependencies: ["PlatformAbstraction", "ScannerCore", "Snapshots"],
            path: "Tests/SnapshotsTests",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "SiftPlatformMacOSTests",
            dependencies: ["PlatformAbstraction", "SiftPlatformMacOS"],
            path: "Tests/SiftPlatformMacOSTests",
            swiftSettings: [.swiftLanguageMode(.v6)]
        )
    ]
)
