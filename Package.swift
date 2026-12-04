// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Kacha",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "KachaCore", targets: ["KachaCore"]),
        .executable(name: "KachaApp", targets: ["KachaApp"])
    ],
    targets: [
        .target(
            name: "KachaCore",
            dependencies: [],
            path: "Sources/KachaCore",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("CoreImage"),
                .linkedFramework("Vision"),
                .linkedFramework("UniformTypeIdentifiers"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("PDFKit")
            ]
        ),
        .executableTarget(
            name: "KachaApp",
            dependencies: ["KachaCore"],
            path: "Sources/KachaApp",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("ScreenCaptureKit"),
                .linkedFramework("Carbon"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("Vision"),
                .linkedFramework("CoreImage"),
                .linkedFramework("CoreMedia"),
                .linkedFramework("UniformTypeIdentifiers")
            ]
        ),
        .testTarget(
            name: "KachaCoreTests",
            dependencies: ["KachaCore"],
            path: "Tests/KachaCoreTests"
        )
    ]
)
