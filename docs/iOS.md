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
3. **Done:** the iPhone app, described by `iOS/project.yml` (XcodeGen; no `.xcodeproj` is
   committed). Its sources are `iOS/ProEncrypter/` plus the shared folder; CI builds it for the
   simulator.
   - pick files from Files (`fileImporter`) or Photos (`PhotosPicker`); each is copied into a
     private folder first (`ImportedFileStore`), since another app's file may vanish
   - password with the same strength meter and generator
   - encrypt / decrypt with progress; results go to the app's Documents folder (Files › On My
     iPhone › ProEncrypter) and can be shared or saved anywhere from the share sheet
   - in-memory preview of images, PDF, text, audio and video; archives list their files, preview
     one, or restore all into Documents; "Share" sends a short-lived private copy
   - text blocks (encrypt, decrypt, copy, share)
   - settings: security level, combine into one file, hide names and sizes, Keychain, auto-clear
   - leaving the app clears passwords and previews (when auto-clear is on)
   - keyfiles: choose one from Files, or create one (saved in Documents, then the share sheet)
   - tapping a `.pxenc` file in Files, or "Open in ProEncrypter" from another app, adds it
4. **Done:** Share extension. "ProEncrypter" in any app's share sheet (files, photos, videos)
   encrypts them, or decrypts `.pxenc` files, with the same view model as the app; the results
   go to "Save to Files" or the share sheet, and nothing is kept once it closes.
5. **Done:** saved Keychain passwords need Face ID, Touch ID or the passcode on every use; on
   the iPad the file list and the password panel sit side by side.
6. **Done:** English and Persian (the Mac's string tables, bundled into the app and the
   extension). Choose the language in iOS Settings › ProEncrypter › Language.
7. **Done:** the Face ID prompt in Persian (`iOS/Localization/*/InfoPlist.strings`); shared
   copies from a preview are deleted as soon as the preview closes.
8. **Done:** Verify Integrity and Change Password (swipe or long press on an encrypted file);
   the re-encrypted file is also kept in Documents.
9. **Done:** drop files onto the Files screen (iPad multitasking, or inside the app).
10. **Done:** Home Screen quick actions: Encrypt Photos (opens the photo picker on the Files
    tab) and Encrypt Text (opens the Text tab), declared in `project.yml` and translated in
    `InfoPlist.strings`; `QuickActionInbox` holds a cold-launch action until the views exist.
11. Next: a check of the RTL layout on a device (by hand).

## Run it

On a Mac with Xcode 16 and [XcodeGen](https://github.com/yonaskolb/XcodeGen):

```bash
brew install xcodegen
cd iOS && xcodegen generate && open ProEncrypter.xcodeproj
```

Pick the ProEncrypter scheme and an iPhone simulator, then Run. For a real iPhone, choose your
team under Signing & Capabilities (and change the bundle identifier if Xcode asks).

## Needs on the Mac

Xcode 16 and an Apple ID to run on a device (a free account re-signs every 7 days; the paid
programme is needed for TestFlight / App Store). CI can build and test in the simulator only.
