// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SwiftAttemptFence",
    platforms: [.macOS(.v13), .iOS(.v16), .tvOS(.v16), .watchOS(.v9)],
    products: [.library(name: "AttemptFence", targets: ["AttemptFence"])],
    targets: [
        .target(name: "AttemptFence"),
        .testTarget(name: "AttemptFenceTests", dependencies: ["AttemptFence"]),
    ]
)
