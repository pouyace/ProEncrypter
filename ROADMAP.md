# Roadmap & Review Log

Development happens in ~30-minute iterations. Each iteration picks the next items below,
implements them with tests, keeps CI green, and records a short clean-code /
architecture review in the log at the bottom.

## Backlog (top = next)

- [ ] "Delete original after encrypting" option (secure: only after successful verify)
- [ ] Remember settings (output folder, options) with `@AppStorage`
- [ ] Settings window (⌘,): security level (iterations), chunk size, defaults
- [ ] Register `.pxenc` document type + app icon so Finder shows a lock icon and opens the app
- [ ] Open-with / drop on Dock icon support
- [ ] Generate strong password button (+ copy to clipboard)
- [ ] Menu bar commands (Add Files ⌘O, Start ⌘↩, Cancel ⌘.)
- [ ] Notifications + sound when a long batch finishes
- [ ] Encrypt multiple files into one archive
- [ ] Store password in Keychain (optional, per-file)
- [ ] Verify mode: check password/integrity without writing output
- [ ] Quick Look-style preview of decrypted image/text in memory (no file written)
- [ ] View-model unit tests with a fake `FileProcessing`
- [ ] Localisation (English / فارسی)

## Done

- [x] v1 engine: AES-256-GCM, PBKDF2, chunked streaming, metadata, tamper detection
- [x] SwiftUI UI: drop zone, file queue, password panel, strength meter, progress, cancel
- [x] CI on macOS runners (build, test, package `.app`)
- [x] Folder support: drop/browse folders, files collected recursively (hidden files & packages skipped)
- [x] "Hide file names" option: random output name, real name restored on decrypt

## Review log

### Iteration 1 — foundation
- Split into `EncryptionCore` (pure logic) and `ProEncrypterApp` (UI) to respect the dependency rule.
- Value types + protocols (`KeyDeriving`, `FileProcessing`) at the seams for testability.
- Atomic writes via temp file + move; never overwrites existing files.
- Untrusted input hardening: header bounds (iterations, chunk size), record length limits,
  file-name sanitising against path traversal.

### Iteration 2 — folders & hidden names
- New `FileCollector` lives in the core (pure, tested) instead of the view model; the VM asks the
  `FileProcessing` service to expand a selection, keeping file-system logic out of the UI layer.
- Replaced the growing `process(password:outputDirectory:…)` parameter list with a
  `ProcessingSettings` value (Introduce Parameter Object) — new options no longer change the protocol.
- `EncryptionOptions` is a separate type from `CryptoConfiguration`: per-run user choices vs. engine tuning.
