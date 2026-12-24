// swift-tools-version: 6.2
import PackageDescription

/// The compiler at its strictest. `project.yml` sets the same for the app's own targets.
///
/// Two checks of Swift's next language mode are on. The other changes in it stay off: they do not find mistakes, but
/// change where async code runs, or what a library shows to the code that imports it.
let strict: [SwiftSetting] = [
    .treatAllWarnings(as: .error),
    .strictMemorySafety(),
    .enableUpcomingFeature("ExistentialAny"),
    .enableUpcomingFeature("MemberImportVisibility"),
]

let package = Package(
    name: "ParcFermeKit",
    // macOS is here only so that `swift test` can run the package's tests without a simulator.
    platforms: [.iOS(.v26), .macOS(.v26), .watchOS(.v26)],
    products: [
        .library(name: "ParcFermeKit", targets: ["ParcFermeKit"])
    ],
    targets: [
        .target(name: "ParcFermeKit", resources: [.process("Resources")], swiftSettings: strict),
        .testTarget(
            name: "ParcFermeKitTests", dependencies: ["ParcFermeKit"], exclude: ["Recorded/README.md"],
            resources: [.process("Recorded")], swiftSettings: strict),
    ]
)
