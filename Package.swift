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
        .library(name: "ReclaimPlatformMacOS", targets: ["ReclaimPlatformMacOS"]),
        .library(name: "ReclaimWidget", targets: ["ReclaimWidget"]),
        .executable(name: "Reclaim", targets: ["ReclaimApp"]),
        .executable(name: "ReclaimHelper", targets: ["ReclaimHelper"]),
        .executable(name: "reclaim-bench", targets: ["ReclaimCLI"])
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
            name: "ReclaimPlatformMacOS",
            dependencies: ["PlatformAbstraction"],
            path: "Sources/ReclaimPlatformMacOS",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),

        // WidgetKit Desktop / Notification Center Storage Widget
        .target(
            name: "ReclaimWidget",
            dependencies: ["PlatformAbstraction", "ReclaimPlatformMacOS"],
            path: "Sources/ReclaimWidget",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),

        // Privileged XPC LaunchDaemon Helper (optional, opt-in via SMAppService)
        .executableTarget(
            name: "ReclaimHelper",
            path: "Sources/ReclaimHelper",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),

        // Linux Platform Implementations (POSIX/inotify/freedesktop Trash; stubbed on macOS)
        .target(
            name: "ReclaimPlatformLinux",
            dependencies: ["PlatformAbstraction"],
            path: "Sources/ReclaimPlatformLinux",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),

        // macOS Native Application (SwiftUI + AppKit)
        .executableTarget(
            name: "ReclaimApp",
            dependencies: [
                "PlatformAbstraction",
                "ScannerCore",
                "RulesEngine",
                "CleanupPlanner",
                "Snapshots",
                "ReclaimPlatformMacOS"
            ],
            path: "Sources/ReclaimApp",
            resources: [
                .process("Resources")
            ],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),

        // CLI Benchmark & Diagnostics Tool (M0 spike / CI perf checks)
        .executableTarget(
            name: "ReclaimCLI",
            dependencies: [
                "PlatformAbstraction",
                "ScannerCore",
                "RulesEngine",
                "CleanupPlanner",
                "Snapshots",
                "ReclaimPlatformMacOS"
            ],
            path: "Sources/ReclaimCLI",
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
            name: "ReclaimPlatformMacOSTests",
            dependencies: ["PlatformAbstraction", "ReclaimPlatformMacOS"],
            path: "Tests/ReclaimPlatformMacOSTests",
            swiftSettings: [.swiftLanguageMode(.v6)]
        )
    ]
)
