// swift-tools-version: 6.2

import PackageDescription

let settings: [SwiftSetting] = [.enableUpcomingFeature("NonisolatedNonsendingByDefault")]

let package = Package(
    name: "AsideCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "AsideCore", targets: ["AsideCore"])],
    targets: [
        .target(name: "AsideCore", swiftSettings: settings),
        .testTarget(name: "AsideCoreTests", dependencies: ["AsideCore"], swiftSettings: settings),
    ]
)
