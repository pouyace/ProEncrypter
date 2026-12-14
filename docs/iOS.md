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
2. Shared module `ProEncrypterKit` (iOS + macOS): move the view models, `FileItem`,
   `BatchSummary`, preferences, Keychain vault and the preview/processing services into it.
   Platform bits go behind small protocols, injected by each app:
   - opening a file in another app (`NSWorkspace` / share sheet)
   - pasteboard writing (`NSPasteboard` / `UIPasteboard`)
   - images in previews (`NSImage` / `UIImage`, via `#if canImport(UIKit)` in one place)
   The Mac app then becomes views + composition root on top of it; its tests move along.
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
