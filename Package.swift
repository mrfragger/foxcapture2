// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "FoxCapture2",
    platforms: [.macOS("15.0")],
    targets: [
        .target(
            name: "FoxCaptureCore",
            path: "Sources"
        ),
        .executableTarget(
            name: "FoxCapture2",
            dependencies: ["FoxCaptureCore"],
            path: "FoxCapture2",
            exclude: ["Info.plist"]
        ),
        .testTarget(
            name: "FoxCaptureTests",
            dependencies: ["FoxCaptureCore"],
            path: "Tests"
        )
    ]
)
