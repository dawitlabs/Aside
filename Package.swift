// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "Aside",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "Aside", targets: ["Aside"])],
    dependencies: [.package(path: "Packages/AsideCore")],
    targets: [
        .target(
            name: "Aside",
            dependencies: ["AsideCore"],
            swiftSettings: [
                .defaultIsolation(MainActor.self),
                .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
            ],
            linkerSettings: [
                .unsafeFlags(["-platform_version", "ios", "17.0", "27.1"].flatMap { ["-Xlinker", $0] }),
            ]
        ),
    ]
)
