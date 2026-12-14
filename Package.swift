// swift-tools-version:5.9
import Foundation
import PackageDescription

/// The engine runs on iPhone too; the app and `pxenc` are macOS-only. With
/// `PROENCRYPTER_CORE_ONLY=1` the package holds just the engine and its tests, which is how CI
/// builds and tests it for an iOS simulator (xcodebuild would otherwise try the Mac targets too).
let coreOnly = ProcessInfo.processInfo.environment["PROENCRYPTER_CORE_ONLY"] != nil

let coreTargets: [Target] = [
    // Pure, UI-free encryption engine. Everything here is unit tested.
    .target(name: "EncryptionCore"),
    .testTarget(
        name: "EncryptionCoreTests",
        dependencies: ["EncryptionCore"]
    )
]

let macTargets: [Target] = [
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
    // View-model and app-service tests, using a fake FileProcessing.
    .testTarget(
        name: "ProEncrypterAppTests",
        dependencies: ["ProEncrypterApp", "EncryptionCore"]
    )
]

let package = Package(
    name: "ProEncrypter",
    platforms: [.macOS(.v13), .iOS(.v16)],
    products: [.library(name: "EncryptionCore", targets: ["EncryptionCore"])] + (coreOnly ? [] : [
        .executable(name: "ProEncrypter", targets: ["ProEncrypterApp"]),
        .executable(name: "pxenc", targets: ["pxenc"])
    ]),
    targets: coreTargets + (coreOnly ? [] : macTargets)
)
