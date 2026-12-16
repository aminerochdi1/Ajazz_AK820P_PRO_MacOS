// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "AK820",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "AK820",
            path: "Sources/AK820",
            linkerSettings: [
                .linkedFramework("IOKit"),
                .linkedFramework("CoreBluetooth"),
            ]
        )
    ]
)
