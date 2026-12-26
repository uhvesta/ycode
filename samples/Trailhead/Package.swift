// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Trailhead",
    targets: [
        .target(name: "Trailhead"),
        .testTarget(name: "TrailheadTests", dependencies: ["Trailhead"]),
    ]
)
