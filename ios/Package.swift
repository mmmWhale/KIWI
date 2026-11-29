// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DuoMatrixShared",
    platforms: [
        .iOS(.v18),
        .macOS(.v15)
    ],
    products: [
        .library(
            name: "DuoMatrixShared",
            targets: ["DuoMatrixShared"]
        )
    ],
    targets: [
        .target(
            name: "DuoMatrixShared",
            path: "Shared"
        )
    ]
)
