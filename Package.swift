// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Dayflip",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "Dayflip", targets: ["FlipClock"]),
    ],
    targets: [
        .executableTarget(name: "FlipClock"),
        .testTarget(name: "FlipClockTests", dependencies: ["FlipClock"]),
    ]
)
