// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "lut_transformer",
    platforms: [.iOS(.v13)],
    products: [
        .library(name: "lut-transformer", targets: ["lut_transformer"])
    ],
    dependencies: [
        .package(name: "FlutterFramework", path: "../FlutterFramework")
    ],
    targets: [
        .target(
            name: "lut_transformer",
            dependencies: [
                .product(name: "FlutterFramework", package: "FlutterFramework")
            ]
        )
    ]
)
