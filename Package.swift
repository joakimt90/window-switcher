// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "WindowSwitcher",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .executable(
            name: "WindowSwitcher",
            targets: ["WindowSwitcher"]
        )
    ],
    targets: [
        .target(
            name: "GestureSafety",
            path: "Sources/GestureSafety",
            publicHeadersPath: "include"
        ),
        .executableTarget(
            name: "WindowSwitcher",
            dependencies: ["GestureSafety"],
            path: "Sources/WindowSwitcher",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        ),
        .testTarget(
            name: "WindowSwitcherTests",
            dependencies: ["WindowSwitcher"],
            path: "Tests/WindowSwitcherTests",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        )
    ]
)
