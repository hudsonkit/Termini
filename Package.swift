// swift-tools-version: 5.9
import Foundation
import PackageDescription

let fileManager = FileManager.default
// Prefer the directory containing *this* Package.swift so the local-vendor
// preference works the same way whether Termini is built directly or as a
// SwiftPM dependency of another package (where PWD/cwd point at the
// consumer, not Termini).
let packageRootCandidates = [
    URL(fileURLWithPath: #filePath).deletingLastPathComponent(),
    ProcessInfo.processInfo.environment["PWD"].map(URL.init(fileURLWithPath:)),
    URL(fileURLWithPath: fileManager.currentDirectoryPath),
].compactMap { $0 }
let packageRoot = packageRootCandidates.first(where: {
    fileManager.fileExists(atPath: $0.appending(path: "Package.swift").path)
}) ?? packageRootCandidates[0]
let localGhosttyKitRelativePath = "vendor/ghostty/macos/GhosttyKit.xcframework"
let localGhosttyKitAbsolutePath = packageRoot.appending(path: localGhosttyKitRelativePath).path
let bundledGhosttyKitExists = fileManager.fileExists(atPath: localGhosttyKitAbsolutePath)
// 0.2.0 tracks Ghostty main (86836ac85, Dec 2026) plus Termini embedding
// APIs (`write_to_host_cb`, `ghostty_surface_process_output`, font config
// setters) and the iOS build upstream removed. This base carries the libxev
// fix that wakes Ghostty's threads on iOS. See patches/ghostty/0.2.0.
//
// Local development: drop the rebuilt xcframework into
// `vendor/ghostty/macos/GhosttyKit.xcframework` and the local-vendor
// preference above will use it. The URL below is consumed when no local
// vendor is present (CI, downstream packages).
let releaseGhosttyKitURL = "https://github.com/arach/Termini/releases/download/ghosttykit-0.2.0/GhosttyKit.xcframework.zip"
let releaseGhosttyKitChecksum = "e27ce09e65d8346e27e43c5df3c0e4158cdacf4d18668654e386f709b8e87739"

let ghosttyKitTarget: Target =
    if bundledGhosttyKitExists {
        .binaryTarget(
            name: "GhosttyKit",
            path: localGhosttyKitRelativePath
        )
    } else {
        .binaryTarget(
            name: "GhosttyKit",
            url: releaseGhosttyKitURL,
            checksum: releaseGhosttyKitChecksum
        )
    }

let terminalLinkerSettings: [LinkerSetting] = [
    .linkedLibrary("c++"),
    .linkedFramework("AppKit", .when(platforms: [.macOS])),
    .linkedFramework("Carbon", .when(platforms: [.macOS])),
    .linkedFramework("CoreGraphics"),
    .linkedFramework("CoreText"),
    .linkedFramework("Metal"),
    .linkedFramework("UIKit", .when(platforms: [.iOS])),
    .linkedFramework("QuartzCore", .when(platforms: [.iOS]))
]

let package = Package(
    name: "Termini",
    platforms: [
        .macOS(.v14),
        .iOS(.v17)
    ],
    products: [
        .library(
            name: "Termini",
            targets: ["Termini"]
        ),
        .library(
            name: "TerminiSSH",
            targets: ["TerminiSSH"]
        ),
        .library(
            name: "TerminiWorker",
            targets: ["TerminiWorker"]
        ),
        .executable(
            name: "TerminiDemo",
            targets: ["TerminiDemo"]
        )
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-nio.git", from: "2.97.0"),
        .package(url: "https://github.com/apple/swift-nio-ssh.git", from: "0.9.1"),
        .package(url: "https://github.com/apple/swift-nio-transport-services.git", from: "1.26.0")
    ],
    targets: [
        ghosttyKitTarget,
        .target(
            name: "Termini",
            dependencies: [
                "GhosttyKit"
            ],
            linkerSettings: terminalLinkerSettings
        ),
        .target(
            name: "TerminiSSH",
            dependencies: [
                "Termini",
                .product(name: "NIOCore", package: "swift-nio"),
                .product(name: "NIOSSH", package: "swift-nio-ssh"),
                .product(name: "NIOTransportServices", package: "swift-nio-transport-services")
            ]
        ),
        // Host side of the out-of-process worker in Tools/TerminiWorker. It does
        // not link GhosttyKit: the worker does, and it is built by its own script.
        .target(
            name: "TerminiWorker"
        ),
        .executableTarget(
            name: "TerminiDemo",
            dependencies: ["Termini"],
            path: "Examples/TerminiDemo",
            exclude: ["NOTICE.md"],
            resources: [.copy("Fonts"), .copy("Ghostty")]
        ),
        .testTarget(
            name: "TerminiTests",
            dependencies: ["Termini"]
        ),
        .testTarget(
            name: "TerminiWorkerTests",
            dependencies: ["TerminiWorker"]
        ),
        .testTarget(
            name: "TerminiSSHTests",
            dependencies: [
                "TerminiSSH",
                .product(name: "NIOSSH", package: "swift-nio-ssh")
            ]
        )
    ]
)
