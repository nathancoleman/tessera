// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Tessera",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Tessera", targets: ["Tessera"]),
    ],
    targets: [
        .target(name: "TesseraCore"),
        .executableTarget(
            name: "Tessera",
            dependencies: ["TesseraCore"]
        ),
        .testTarget(
            name: "TesseraCoreTests",
            dependencies: ["TesseraCore"]
        ),
    ]
)
