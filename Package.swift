// swift-tools-version:5.9
import Foundation
import PackageDescription

/// The engine runs on iPhone too; the app and `pxenc` are macOS-only. With
/// `PROENCRYPTER_CORE_ONLY=1` the package holds just the engine, its tests and the app code
/// shared with the iPhone app, which is how CI builds and tests them for an iOS simulator
/// (xcodebuild would otherwise try the Mac targets too).
let coreOnly = ProcessInfo.processInfo.environment["PROENCRYPTER_CORE_ONLY"] != nil

let coreTargets: [Target] = [
    // Pure, UI-free encryption engine. Everything here is unit tested.
    .target(name: "EncryptionCore"),
    .testTarget(
        name: "EncryptionCoreTests",
        dependencies: ["EncryptionCore"]
    )
]

/// `Sources/ProEncrypterApp/Shared` (view models, models, services, a few small views) is compiled into the Mac
/// app as part of its target and into the iPhone app by its Xcode project. Only in core-only
/// mode, where the Mac target does not exist, is it a target of its own, so CI proves it builds
/// for iOS without making every type `public`.
let sharedForIOS: [Target] = [
    .target(
        name: "ProEncrypterShared",
        dependencies: ["EncryptionCore"],
        path: "Sources/ProEncrypterApp/Shared"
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
    products: [.library(name: "EncryptionCore", targets: ["EncryptionCore"])] + (coreOnly ? [
        .library(name: "ProEncrypterShared", targets: ["ProEncrypterShared"])
    ] : [
        .executable(name: "ProEncrypter", targets: ["ProEncrypterApp"]),
        .executable(name: "pxenc", targets: ["pxenc"])
    ]),
    targets: coreTargets + (coreOnly ? sharedForIOS : macTargets)
)
