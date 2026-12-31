// swift-tools-version: 5.10
import PackageDescription

let package = Package(name: "ProjectObservatory", platforms: [.macOS(.v14)],
    targets: [
        .target(name: "Orbit"),
        .executableTarget(name: "Observatory", dependencies: ["Orbit"]),
        .executableTarget(name: "observe", dependencies: ["Orbit"]),
        .testTarget(name: "OrbitTests", dependencies: ["Orbit"])
    ])
