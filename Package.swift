// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "OFDQuickLook",
    platforms: [
        .macOS(.v12)
    ],
    products: [
        // Core library for parsing & rendering OFD files
        .library(
            name: "OFDQuickLook",
            type: .dynamic,
            targets: ["OFDQuickLook"]
        ),
        // CLI tool: convert OFD to PNG
        .executable(
            name: "ofd2png",
            targets: ["ofd2png"]
        )
    ],
    targets: [
        .target(
            name: "OFDQuickLook",
            path: "Sources/OFDQuickLook"
        ),
        .executableTarget(
            name: "ofd2png",
            dependencies: ["OFDQuickLook"],
            path: "Sources/ofd2png"
        )
    ]
)
