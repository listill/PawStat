// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PawStat",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "PawStatCore", targets: ["PawStatCore"]),
        .library(name: "PawStatCollector", targets: ["PawStatCollector"]),
        .library(name: "PawStatPixelScene", targets: ["PawStatPixelScene"]),
        .library(name: "PawStatScreenSaver", targets: ["PawStatScreenSaver"]),
        .executable(name: "PawStatHost", targets: ["PawStatHostCLI"]),
        .executable(name: "PawStatMac", targets: ["PawStatMacApp"]),
        .executable(name: "PawStatFanHelper", targets: ["PawStatFanHelper"])
    ],
    targets: [
        .target(
            name: "PawStatCore",
            dependencies: []
        ),
        .target(
            name: "PawStatCollector",
            dependencies: ["PawStatCore"],
            linkerSettings: [
                .linkedFramework("IOKit", .when(platforms: [.macOS])),
                .linkedFramework("CoreAudio", .when(platforms: [.macOS])),
                .linkedFramework("SystemConfiguration", .when(platforms: [.macOS])),
                .linkedFramework("CoreWLAN", .when(platforms: [.macOS])),
                .linkedFramework("AppKit", .when(platforms: [.macOS])),
                .linkedFramework("ImageIO"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("CoreImage"),
                .linkedFramework("Vision")
            ]
        ),
        .target(
            name: "PawStatPixelScene",
            dependencies: ["PawStatCore"],
            linkerSettings: [
                .linkedFramework("IOSurface", .when(platforms: [.macOS])),
                .linkedFramework("ImageIO"),
                .linkedFramework("SwiftUI")
            ]
        ),
        .target(
            name: "PawStatScreenSaver",
            dependencies: ["PawStatCore", "PawStatPixelScene"],
            linkerSettings: [
                .linkedFramework("ScreenSaver", .when(platforms: [.macOS])),
                .linkedFramework("AppKit", .when(platforms: [.macOS])),
                .linkedFramework("QuartzCore", .when(platforms: [.macOS])),
                .linkedFramework("IOSurface", .when(platforms: [.macOS]))
            ]
        ),
        .executableTarget(
            name: "PawStatHostCLI",
            dependencies: ["PawStatCore", "PawStatCollector"]
        ),
        .executableTarget(
            name: "PawStatMacApp",
            dependencies: ["PawStatCore", "PawStatCollector", "PawStatPixelScene"]
        ),
        .executableTarget(
            name: "PawStatFanHelper",
            dependencies: ["PawStatCore", "PawStatCollector"]
        ),
        .testTarget(
            name: "PawStatCoreTests",
            dependencies: ["PawStatCore", "PawStatCollector", "PawStatPixelScene"]
        )
    ]
)
