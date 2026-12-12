// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "GazeKit",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "GazeCore", targets: ["GazeCore"]),
        .library(name: "GazeSignals", targets: ["GazeSignals"]),
        .library(name: "GazeUI", targets: ["GazeUI"]),
    ],
    targets: [
        .target(name: "GazeCore", resources: [.process("Resources")]),
        .target(name: "GazeSignals", dependencies: ["GazeCore"]),
        .target(name: "GazeUI", dependencies: ["GazeCore"]),
        .testTarget(name: "GazeCoreTests", dependencies: ["GazeCore"]),
        .testTarget(name: "GazeSignalsTests", dependencies: ["GazeSignals"]),
        .testTarget(name: "GazeUITests", dependencies: ["GazeUI", "GazeCore"]),
    ]
)
