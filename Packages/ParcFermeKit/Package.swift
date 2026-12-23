// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "ParcFermeKit",
    // macOS is here only so that `swift test` can run the package's tests without a simulator.
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "ParcFermeKit", targets: ["ParcFermeKit"])
    ],
    targets: [
        .target(name: "ParcFermeKit", resources: [.process("Resources")]),
        .testTarget(name: "ParcFermeKitTests", dependencies: ["ParcFermeKit"]),
    ]
)
