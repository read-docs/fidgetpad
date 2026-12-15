// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "FidgetPad",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "FidgetPad",
            path: "Sources/FidgetPad",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("Carbon"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("AVFoundation"),
            ]
        )
    ]
)
