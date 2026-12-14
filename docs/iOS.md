# iPhone app — plan

Goal: an iPhone (and iPad) app that opens and creates the same `.pxenc` files as the Mac app,
with as little new code as possible.

## What is shared

| Part | iPhone |
|---|---|
| `EncryptionCore` (format, crypto, archives, keyfiles, text blocks, password change) | Used as is. `Package.swift` declares iOS 16, and CI runs every engine test in an iOS simulator (`ios-core` job, `PROENCRYPTER_CORE_ONLY=1`). |
| View models (`EncryptionViewModel`, `PreviewModel`, `ChangePasswordModel`, `TextEncryptionModel`) | Foundation/Combine only, except `PreviewModel`'s default "open file" (AppKit) and the models they use (`FilePreview` uses `NSImage`). To be moved into a shared module. |
| Services (Keychain, preferences, preview, processing, clipboard) | Mostly Foundation; the clipboard, opened copies and file promises are Mac-only. |
| Views, menus, Finder Services, drag and drop, `pxenc` | Mac-only. iPhone gets its own small SwiftUI screens. |

## Steps

1. **Done:** engine builds and is tested on iOS in CI.
2. **Done:** shared code. Instead of a separate module (which would have meant marking every
   type and member `public`), the platform-neutral files live in
   `Sources/ProEncrypterApp/Shared/` and are compiled straight into each app: the Mac app as
   part of its target, the iPhone app by listing the folder in its project. In core-only mode
   the folder is its own `ProEncrypterShared` target, and CI builds it for an iOS simulator.
   Platform bits are injected by each app's composition root:
   - finish sound/notification: `BatchCompletionNotifying` (Mac: `SystemBatchNotifier`)
   - opening a file in another app: `PreviewModel(openFile:)` (Mac: `NSWorkspace`)
   - preview images: `PlatformImage` (`NSImage` / `UIImage`, chosen in one file)
   The view-model tests stay in `ProEncrypterAppTests` (run on the Mac).
3. iPhone app target, described as an XcodeGen `project.yml` (no committed `.xcodeproj`):
   - pick files from Files or Photos (`fileImporter`, `PhotosPicker`), or share into the app
   - password field (with the same strength meter and generator), optional keyfile
   - encrypt / decrypt with progress, results saved back to Files (`fileExporter`) or shared
   - in-memory preview (QuickLook-style for images, PDF, text, audio/video)
   - encrypt text blocks
   - Face ID for remembered passwords
4. Later: Share extension ("Encrypt with ProEncrypter"), Files app document types, iPad layout.

## Needs on the Mac

Xcode 16 and an Apple ID to run on a device (a free account re-signs every 7 days; the paid
programme is needed for TestFlight / App Store). CI can build and test in the simulator only.
