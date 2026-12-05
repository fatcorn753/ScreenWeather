// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ScreenWeather",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "ScreenWeather", targets: ["ScreenWeather"])
    ],
    targets: [
        .executableTarget(
            name: "ScreenWeather",
            path: "Sources/ScreenWeather",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        )
    ]
)
