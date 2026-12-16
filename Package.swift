// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Monitch",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "MonitchCore", targets: ["MonitchCore"]),
        .library(name: "MonitchDDC", targets: ["MonitchDDC"]),
        .executable(name: "MonitchProbe", targets: ["MonitchProbe"]),
    ],
    targets: [
        .target(name: "MonitchCore"),
        .target(name: "MonitchDDC", dependencies: ["MonitchCore"]),
        .executableTarget(name: "MonitchProbe", dependencies: ["MonitchCore", "MonitchDDC"]),
        .testTarget(name: "MonitchCoreTests", dependencies: ["MonitchCore"]),
    ]
)
