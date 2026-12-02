// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "EasyWindow",
    platforms: [.macOS(.v15)],
    products: [
        .executable(name: "EasyWindow", targets: ["EasyWindow"])
    ],
    targets: [
        .executableTarget(
            name: "EasyWindow",
            path: "Sources/EasyWindow",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("Carbon"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("ServiceManagement")
            ]
        ),
        .testTarget(
            name: "EasyWindowTests",
            dependencies: ["EasyWindow"],
            path: "Tests/EasyWindowTests"
        )
    ],
    swiftLanguageModes: [.v5]
)
