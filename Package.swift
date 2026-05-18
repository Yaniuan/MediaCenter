// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MediaCenter",
    platforms: [
        .macOS(.v14)
    ],
    dependencies: [
        // Uncomment when ready to add VLCKit:
        // .package(url: "https://github.com/videolan/vlckit-spm", from: "3.6.0"),
        .package(url: "https://github.com/scinfu/SwiftSoup.git", from: "2.7.0")
    ],
    targets: [
        .executableTarget(
            name: "MediaCenter",
            dependencies: [
                // Uncomment when ready to add VLCKit:
                // .product(name: "VLCKit", package: "vlckit-spm"),
                .product(name: "SwiftSoup", package: "SwiftSoup")
            ],
            path: ".",
            exclude: ["Scripts"],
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
