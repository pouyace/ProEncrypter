# Roadmap & Review Log

Development happens in ~30-minute iterations. Each iteration picks the next items below,
implements them with tests, keeps CI green, and records a short clean-code /
architecture review in the log at the bottom.

## Backlog (top = next)

- [ ] Register `.pxenc` document type + app icon so Finder shows a lock icon and opens the app
- [ ] Open-with / drop on Dock icon support
- [ ] Menu bar commands (Add Files ⌘O, Start ⌘↩, Cancel ⌘.)
- [ ] Notifications + sound when a long batch finishes
- [ ] Encrypt multiple files into one archive
- [ ] Store password in Keychain (optional, per-file)
- [ ] Quick Look-style preview of decrypted image/text in memory (no file written)
- [ ] View-model unit tests with a fake `FileProcessing`
- [ ] Localisation (English / فارسی)

## Done

- [x] v1 engine: AES-256-GCM, PBKDF2, chunked streaming, metadata, tamper detection
- [x] SwiftUI UI: drop zone, file queue, password panel, strength meter, progress, cancel
- [x] CI on macOS runners (build, test, package `.app`)
- [x] Folder support: drop/browse folders, files collected recursively (hidden files & packages skipped)
- [x] "Hide file names" option: random output name, real name restored on decrypt
- [x] Verify API: authenticate password + every byte without writing output (`FileDecryptor.verify`)
- [x] "Move originals to Trash" option — only after the encrypted copy verifies
- [x] Remember output folder and options between launches (password never stored)
- [x] Settings window (⌘,): security level (Standard / High / Maximum) and default options
- [x] Generate strong password (no look-alike characters) + copy to clipboard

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

### Iteration 3 — verify, trash originals, remembered settings
- `FileDecryptor` had decrypt-specific streaming; extracted a private `OpenedContainer` (header →
  key → authenticated metadata) with a `streamPlaintext(sink:)` so `decrypt` and `verify` share
  one code path instead of duplicating the record loop.
- New `EncryptionWorkflow` use-case layer composes encryptor + decryptor + `OriginalFileDisposing`.
  Keeps `FileEncryptor` single-purpose; disposal is injected so tests never touch the real Trash.
- Safety ordering: encrypt → verify → trash. A copy that fails verification is deleted and the
  original stays put. Trash (not delete) keeps mistakes recoverable.
- View model: the three loose option properties became one `Preferences` value persisted by
  `PreferencesStore` (UserDefaults behind a small struct, so it can be swapped in tests).
  Options UI split into a private `OptionsRow` bound to `$viewModel.preferences`.

### Iteration 4 — settings window & password generator
- Preferences were owned by the main window's view model, which a second window cannot share.
  Introduced `PreferencesModel` as the single source of truth, created in the `App` initialiser
  (composition root) and injected into both windows; the VM now only *reads* it at run start.
- `SecurityLevel` lives in the core and maps to `CryptoConfiguration`; the service takes a
  `WorkflowFactory` closure instead of a fixed workflow so the level can change per run while
  staying injectable. No format change: iterations are already stored per file.
- Removed duplication between the action bar and Settings by extracting `OutputFolderRow` and
  `EncryptionOptionToggles` into `Views/Components`.
- `PasswordGenerator` is generic over `RandomNumberGenerator` (testable), guarantees every
  character class and avoids ambiguous glyphs. Clipboard access stays in the view (AppKit).
