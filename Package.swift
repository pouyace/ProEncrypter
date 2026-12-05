// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "ProEncrypter",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "ProEncrypter", targets: ["ProEncrypterApp"]),
        .library(name: "EncryptionCore", targets: ["EncryptionCore"]),
        .executable(name: "pxenc", targets: ["pxenc"])
    ],
    targets: [
        // Pure, UI-free encryption engine. Everything here is unit tested.
        .target(name: "EncryptionCore"),
        // SwiftUI front-end (MVVM). Depends only on the core's public API.
        .executableTarget(
            name: "ProEncrypterApp",
            dependencies: ["EncryptionCore"]
        ),
        // Command-line front-end: argument parsing and running, testable without a process.
        .target(
            name: "PXEncCLI",
            dependencies: ["EncryptionCore"]
        ),
        .executableTarget(
            name: "pxenc",
            dependencies: ["PXEncCLI"]
        ),
        .testTarget(
            name: "PXEncCLITests",
            dependencies: ["PXEncCLI", "EncryptionCore"]
        ),
        .testTarget(
            name: "EncryptionCoreTests",
            dependencies: ["EncryptionCore"]
        ),
        // View-model and app-service tests, using a fake FileProcessing.
        .testTarget(
            name: "ProEncrypterAppTests",
            dependencies: ["ProEncrypterApp", "EncryptionCore"]
        )
    ]
)
