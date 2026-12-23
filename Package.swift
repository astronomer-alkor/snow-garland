// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "SnowGarland",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "SnowGarland",
            path: "Sources/SnowGarland",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SpriteKit"),
                .linkedFramework("ServiceManagement"),
            ]
        )
    ]
)
