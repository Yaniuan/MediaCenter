// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MediaCenter",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v14)
    ],
    dependencies: [
        .package(url: "https://github.com/scinfu/SwiftSoup.git", from: "2.7.0")
    ],
    targets: [
        .executableTarget(
            name: "MediaCenter",
            dependencies: [
                .product(name: "SwiftSoup", package: "SwiftSoup")
            ],
            path: ".",
            exclude: ["Scripts", "electron"],
            sources: [
                "App",
                "Models",
                "Providers",
                "Views",
                "ViewModels",
                "Services",
                "Utils"
            ],
            resources: [
                .process("Resources")
            ]
        )
    ]
)
