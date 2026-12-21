# Roadmap & Review Log

Development happens in iterations (every 30 minutes at first, now every 5 hours). Each iteration picks the next items below,
implements them with tests, keeps CI green, and records a short clean-code /
architecture review in the log at the bottom.

## Backlog (top = next)

- [ ] Files: "Send…" after encrypting for a contact (share sheet / Mail with the right copy attached)
- [ ] Manual check on an iPhone: RTL layout of every screen with the Persian interface
- [ ] Manual check on a real Mac: RTL layout of every screen with the Persian interface

## Done

- [x] Text: one message for several people — one block each, in any style, each with its own Copy (and Share on iPhone)
- [x] Mac Settings: fixed height (560 pt) with a visible scroll bar instead of growing taller than the screen
- [x] Encrypt for several people at once: tick contacts under "Encrypt for"; each gets their own copy (or archive) in a "For <name>" folder
- [x] Contacts: "Add to Contacts…" straight from an unknown sender's label (files and messages, Mac and iPhone)
- [x] Contacts: rename from the list (Mac pencil button, iPhone swipe or menu); back up / restore the list as a text file
- [x] Sender check: files and messages for a person are signed with My Key (format v5); opened ones say "From Sara" or "From an unknown sender" with the key's fingerprint
- [x] Contacts: QR codes — My Key shown as a code; add a contact by scanning it (iPhone camera) or from a photo/screenshot (Mac and iPhone)
- [x] Share with a person (3b): encrypt text messages for a contact (any block style); blocks sent to me open without a password
- [x] Share with a person (3a): encrypt files *for* a contact ("Encrypt for" picker, no password); files sent to me open with My Key
- [x] Share with a person (2/3): contacts — paste someone's key, name it, check its fingerprint
- [x] Share with a person (1/3): your own key pair, "My Key" in Settings (fingerprint, copy, share)
- [x] CLI: `pxenc armor` / `unarmor` (any style, files or pipes)
- [x] App: switching the style re-writes the encrypted result without encrypting again
- [x] iPhone: reopen on the last used tab
- [x] CLI: `pxenc verify --json`; `--json` now works with every command
- [x] Text block styles: disguise encrypted text as words, emoji or Persian letters
- [x] App: "Copy as Text Block" for small encrypted files, and "Save as File" to turn a block back into one
- [x] New app icon (file turning into cipher, locked), for the Mac and the iPhone
- [x] iPhone: Home Screen quick actions (Encrypt Photos, Encrypt Text)
- [x] CLI: `pxenc encrypt --json` / `decrypt --json` reporting inputs and output paths
- [x] iPad and iPhone: drop files from other apps onto the Files screen
- [x] CLI: `pxenc list --json` (archive entries with path and byte count)
- [x] iPhone: Verify Integrity and Change Password (swipe or long press on an encrypted file); the re-encrypted file is kept in Documents
- [x] CLI: `pxenc info --json` for scripts (format, level, iterations, keyfile, padded)
- [x] App: Settings toggle to delete opened copies as soon as the preview closes (always on for the iPhone)
- [x] iPhone: Persian Face ID prompt (`iOS/Localization/*/InfoPlist.strings`)
- [x] iPhone: English and Persian, from the Mac's string tables; a test fails if an iPhone label has no Persian entry
- [x] iPhone: Face ID / Touch ID / passcode before a password saved in the Keychain is used
- [x] iPad: file list and password panel side by side in wide windows
- [x] iPhone step 4a: Share extension: encrypt (or decrypt) files, photos and videos from any app's share sheet, then Save to Files or share
- [x] iPhone: open `.pxenc` (or any file) from Files / "Open in ProEncrypter"; it joins the queue
- [x] iPhone: keyfile picker and "Create New Keyfile" (saved to Documents, share sheet for a backup)
- [x] iPhone step 3: iPhone app (XcodeGen `iOS/project.yml`): pick from Files/Photos, encrypt/decrypt, share/save, preview, text, settings; built in CI
- [x] iPhone step 2: platform-neutral app code in `ProEncrypterApp/Shared`, built for iOS in CI
- [x] iPhone step 1: EncryptionCore declared for iOS 16; CI tests it in an iOS simulator
- [x] Release workflow: publishing a GitHub Release builds and attaches the app, `pxenc` and checksums
- [x] App: open a previewed file in its default app through a private copy, deleted on lock/quit/next launch
- [x] CLI: `pxenc info -` reads the clear header from a pipe
- [x] App: drag the previewed file out of the preview sheet into Finder or Mail (file promise, no temporary copy)
- [x] CLI: `pxenc verify -` and `pxenc list -` read from standard input too
- [x] App: "Save As…" from a preview, to restore just the file on screen (archive entry or single file)
- [x] CLI: `pxenc decrypt -` reads the encrypted file from standard input
- [x] App: "Copy" button for a text preview, through the sensitive clipboard (cleared after 60 s)
- [x] CLI: `pxenc encrypt - --name <name>` encrypts what is piped in
- [x] App: preview a single file inside an archive (image/text/PDF/audio/video) without restoring it
- [x] CLI: `pxenc decrypt --stdout` streams one file (or one archive entry) to a pipe
- [x] App: preview an archive as its file list, with "Decrypt Selected…" for chosen entries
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
- [x] App icon + `.pxenc` document icon; exported UTI so Finder recognises and opens `.pxenc` files
- [x] Double-click `.pxenc`, "Open With", or drop anything on the Dock icon to queue it
- [x] App-layer test target: view model (fake `FileProcessing`), `FileOpenQueue`, `PreferencesStore`
- [x] Menu bar: File › Add Files… (⌘O); Encryption › Start (⌘↩), Cancel (⌘.), Clear Finished (⌘K)
- [x] Sound after runs longer than 3 s; system notification when the app is in the background
- [x] Preview encrypted images/text in memory (👁 on the row) — nothing is written to disk
- [x] Caps Lock warning under the password field
- [x] "One archive" option: many files → one `.pxenc`; decrypting recreates them in a folder
- [x] Optional Keychain storage of each encrypted file's password; key badge, "Forget Saved Password"
- [x] Drag finished rows out of the list (to Finder, Mail…); context menu with Show in Finder
- [x] Change Password… on encrypted files: re-encrypted stream → stream, never plaintext on disk; atomic swap after verification
- [x] Security level of each `.pxenc` shown on its row, read from the clear header (no password)
- [x] Row selection; Space toggles a Quick Look-style preview, ⌘Y in the Encryption menu
- [x] Weaker-than-current files flagged in orange; "Upgrade Security…" re-encrypts keeping the password
- [x] Finder-like list keys: ↑/↓ move the selection (auto-scrolls), ⌫ removes the selected row
- [x] Accessibility: one spoken summary per row, labelled icon buttons, row commands as VoiceOver actions, Reduce Motion
- [x] Password auto-clear: after 1/5/15 idle minutes (default 5) and when the Mac sleeps or locks
- [x] Key-derivation buffers wiped with `memset_s` on every path; SECURITY.md documents the threat model and limits
- [x] "Upgrade N Weaker Files": one cancellable run with per-row progress; rows stay encrypted and return to pending
- [x] CI: concurrency group (drop superseded runs), 30-min timeout, Node 24 action versions
- [x] Localisation: English + فارسی (right-to-left), language picker in Settings with Restart Now
- [x] Completion notification for upgrade runs ("2 files upgraded"), with failures and cancellations counted
- [x] File sizes in the interface locale's digits ("۱٫۵ مگابایت" in Persian) through one `ByteSize` formatter
- [x] "Hide exact file sizes": Padmé padding in format v2, kept across password changes and upgrades
- [x] ⌘-click multi-selection; "Change Password…" and ⌫ apply to every selected file
- [x] "Verify Integrity" for encrypted files: checks the password and every byte, writes nothing
- [x] Encrypt or decrypt text (⌘T): messages become a padded, armored block to paste into chats or email
- [x] Services menu: "Encrypt or Decrypt with ProEncrypter" for Finder files and for selected text in any app
- [x] Keyfile engine (format v3): password + keyfile via PBKDF2 then HKDF; padding optional per file
- [x] Keyfile UI: choose any file or create a random one; rows flag files that need one; cleared with the password
- [x] Keyfile in Change Password, Upgrade and text blocks; a file's keyfile requirement is preserved
- [x] Opt-in "Remember where the keyfile is": a bookmark that follows moves; one click to use it again
- [x] Add or remove a keyfile on existing files from the Change Password sheet (with or without a new password)
- [x] Preview PDFs (PDFKit) and audio (play/pause, position) from memory, besides images and text
- [x] Preview videos from memory: a resource loader answers AVFoundation's byte-range requests, no temp file
- [x] The keyfile badge names the keyfile that opened the file this session; forgotten by auto-clear
- [x] Sensitive clipboard: copied passwords and decrypted text are concealed and cleared after a minute
- [x] Text preview with the system find bar (⌘F, ⌘G) and selection
- [x] `pxenc` command-line tool (encrypt, decrypt, verify, info), shipped inside the app bundle
- [x] `pxenc --archive <name>`: files and folders into one archive; a progress line in terminals
- [x] Archives keep subfolders (bundle format v2, written only when needed), in the app and in `pxenc`
- [x] zsh completion: `pxenc completion zsh`, generated from the parser's own tables
- [x] List an archive (`pxenc list`) and restore only chosen files or folders (`--only`)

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

### Iteration 5 — app icon, document type, open-from-Finder
- Icons are kept as SVG sources (`Resources/Icons`) with a small render script; `build-app.sh`
  produces `.icns` via `sips`/`iconutil`, so artwork is diffable and reproducible.
- Info.plist exports the `com.proencrypter.pxenc` UTI (Owner rank) and registers `public.item`
  at Alternate rank — ProEncrypter appears in "Open With" without hijacking other file types.
- Files can arrive before any window exists (cold launch by double-click). Rather than a global
  singleton, `AppDelegate` owns a tiny `FileOpenQueue` that buffers until the window attaches a
  handler — explicit, single-responsibility, and the view model stays unaware of AppKit.

### Iteration 6 — app-layer tests
- Added `ProEncrypterAppTests` (SPM can `@testable import` an executable target). The protocol
  seam introduced in iteration 1 pays off: a lock-protected `FakeFileProcessor` drives the view
  model through success, per-file failure and preference propagation with no disk I/O.
- `start()` now returns its `Task`, so callers can await a run deterministically instead of
  polling `isProcessing` — no sleeps in tests.
- `PreferencesStore` and `FileOpenQueue` are tested against an ephemeral `UserDefaults` suite and
  plain closures respectively; nothing touches the user's real defaults.

### Iteration 7 — menu commands & completion notifications
- `processPendingItems` had grown to ~40 lines with three concerns; split into `makeSettings()`
  (snapshot), `process(_:settings:)` (one file) and the loop that also emits a `BatchSummary`.
- `BatchSummary` is a pure value with the wording logic, so it is unit-tested without AppKit;
  `SystemBatchNotifier` is a thin `@MainActor` adapter behind `BatchCompletionNotifying`, and
  tests inject a recorder. It guards `NSApp == nil` (tests) and missing bundle IDs (`swift run`).
- The file picker's presented-state moved from `ContentView` `@State` to the view model so the
  Browse button and ⌘O share one path. `AppCommands` only delegates to the view model.
- Left "Generate password" out of the menu on purpose: the button also copies to the clipboard,
  and a menu path without that would make it easy to lose a generated password.

### Iteration 8 — in-memory preview
- Core: `decryptInMemory` reuses `OpenedContainer.streamPlaintext` with an appending sink, so the
  preview path inherits every integrity check for free. The size limit is enforced from the
  *authenticated* metadata before reading, so a large movie never gets loaded by accident.
- Interface segregation: preview is its own `FilePreviewing` protocol + `FilePreviewService`
  rather than another method on `FileProcessing`; fakes stay small.
- `FilePreview.classify` is a pure function (UTType → image / text / unsupported) with tests,
  including the "dynamic UTType for unknown extensions" edge case.
- Row API: replaced what would have been three loose parameters with a `PreviewAction` value.
- Debt noted: `EncryptionViewModel` is growing (queue + password + run + preview). Added a
  backlog item to extract preview state next.

### Iteration 9 — paying down view-model debt
- Extracted `PreviewModel` (preview sheet, loading row, error) from `EncryptionViewModel`. The main
  VM is back to one job — queue + password + run — and drops a dependency (`FilePreviewing`).
- The two models stay decoupled: `PreviewModel.show(_:password:)` receives the password as an
  argument instead of holding a reference to the main VM; the view composes them
  (`isProcessing && canPreview`). Created at the composition root like the other models.
- Preview tests moved to `PreviewModelTests`, plus a new "one preview at a time" test.
- Caps Lock detection is a reusable `trackingCapsLock(_:)` modifier that removes its event
  monitor on disappear (no leaked monitors when the window closes).

### Iteration 10 — single-archive encryption, streamed
- Rejected the obvious "zip to /tmp, then encrypt" design: it leaves an unencrypted copy on disk.
  Instead `FileEncryptor` now reads from a `ByteSource` (Strategy): `FileByteSource` for one
  file, `BundleByteSource` that synthesises the archive lazily from many files. One encryption
  pipeline serves both; the container format is unchanged (the inner name ends in `.pxbundle`).
- Decryption feeds decrypted chunks into `BundleExtractor`, an incremental state machine, inside
  an `AtomicDirectoryWriter` staging folder — tampering or truncation leaves nothing behind.
- Untrusted entry names go through the new shared `FileNameSanitizer` (also used by metadata,
  removing duplicated logic); collisions inside an archive use `UniqueFileNamer`.
- `FileByteSource` now reads exactly the size measured up front, so a file that grows while being
  encrypted can no longer produce a container whose size check fails.
- Workflow: encrypt→verify→trash generalised into `encryptVerifyingIfNeeded`, shared by single
  files and archives. View model: one `run(_:work:)` helper replaces duplicated status handling;
  `plan(_:combiningIntoArchive:)` is a pure, tested function.

### Iteration 11 — English / فارسی
- SwiftUI literals already resolve as `LocalizedStringKey`; strings built in view models, models
  and the core switched to `String(localized:)`. Two spots typed as `String` silently skipped
  translation (`PasswordField.title`, the "Same folder" fallback) — now `LocalizedStringKey`/localized.
- The core stays resource-free: its messages are keys looked up in the *host app's* table, so a
  different host could supply its own wording. English text is the key, so no English table is
  needed except where wording differs (the list separator).
- Plain `.strings` tables live in `Resources/Localization` and are copied by `build-app.sh` — SPM
  `Bundle.module` for an executable target would add a second bundle to ship for no gain.
- Archive names now format dates with `en_US_POSIX`: a Persian locale would otherwise switch the
  file name to the Solar Hijri calendar and Persian digits mid-way through a sort order.
- Localized interpolation wraps values in bidi isolates (U+2068/U+2069) — right for UI text, wrong
  in a file name, so the archive name concatenates instead of interpolating.
- Language choice is a small `LanguageStore` (per-app `AppleLanguages` override, "System" clears
  it) tested against ephemeral defaults; relaunching is isolated in `AppRelauncher`.
- Tests guard the tables: they must parse, every translation keeps the key's placeholders, and the
  keys the code generates (`%@`, `%lld`) really resolve to the Persian text. CI lints with `plutil`.

### Iteration 12 — Keychain passwords, drag out
- Keyed by *file identity*, not path: `EncryptedFileInspector.fileIdentifier` is the header's random
  salt ‖ nonce prefix — unique per encryption, readable without the password, and unchanged by
  renames, moves or copies. A path key would break on rename and could hand a password to a
  different file that later reused the path.
- Ports and adapters: `PasswordVault` is a core protocol (with `InMemoryPasswordVault`);
  `KeychainPasswordVault` is an app-layer adapter over `SecItem`. `RememberedPasswords` holds the
  policy and is unit-tested in the core with real encrypted files.
- `PasswordCandidates.attempt` tries the saved password, then the typed one, and only moves on for
  `wrongPassword` — damage or cancellation is never "retried" into a misleading error. A stale
  Keychain entry therefore cannot block a correct typed password.
- `containsPassword` asks the Keychain for attributes only, so filling the queue never triggers a
  Keychain prompt; secrets are read only when actually decrypting.
- Saving is best effort after the file is safely written: a Keychain failure must not undo an
  encryption whose password the user just typed.
- One `RememberedPasswords` is created at the composition root and shared by processing and preview.
- `FileItem.Status.output` removes three copies of `if case .completed(let output)` from views.

### Iteration 13 — change password without plaintext on disk
- `OpenedContainer` moved out of `FileDecryptor` and became *pull*-based (`nextPlaintext()`); the
  old push API `streamPlaintext` is now a three-line loop over it, so there is still one record
  loop. The end-of-file and size checks run *before* the final chunk is handed out.
- Re-encryption is pure composition: `DecryptingByteSource` (a `ByteSource` over the old container)
  plugs into the same `FileEncryptor` pipeline used for files and archives — the Strategy from
  iteration 10 paid off again. `FileEncryptor.encrypt(source:…)` gained an internal `outputName`.
- Safety: stage under a hidden unique name → verify with the new password → `replaceItemAt`. Any
  failure deletes the staged copy; tests assert the original is byte-identical and nothing is left.
- The new copy uses the *current* security level, so changing a password also upgrades old files.
- New file identity means the Keychain entry must move: the service captures the old identifier
  first, forgets it, then saves under the new one (`forgetPassword(identifier:)`).
- Interface segregation again: `PasswordChanging` + `ChangePasswordModel` instead of growing
  `FileProcessing`/`EncryptionViewModel`. The `scaled` progress helper moved from the workflow to
  the core so both use cases share it. `PasswordField`/`StrengthMeter` moved to `Components`.
- Rows had three loose callbacks; replaced with a `FileRowView.Actions` value (`nil` hides one).

### Iteration 14 — security level on rows, keyboard preview
- `FileProcessing` had grown two per-file queries (`operation(for:)`, `hasRememberedPassword(for:)`)
  and was about to get a third. Replaced them with one `inspect(_:) -> FileInspection` value:
  a narrower protocol, one call per file, and `refreshInspection` updates every field at once.
  `FileItem.apply(_:)` is the single place that decides encrypted-only details are dropped for
  plain files.
- The operation still comes from the magic bytes, not from a successful header parse, so a file
  with a damaged header is offered for decryption (and explains itself) instead of being
  encrypted a second time.
- `SecurityLevel(iterations:)` maps a header back to the strongest level it meets; counts below
  Standard show no badge rather than a misleading one.
- The "may this row be previewed?" rule existed inline in the list view; the Space key and ⌘Y
  needed it too. `PreviewCoordinator` now owns it, so the three entry points cannot drift and
  `PreviewModel` stays independent of `EncryptionViewModel`.
- `SpaceKeyMonitor` is an `NSViewRepresentable` so it knows its own window: Space only acts in
  the main window or a sheet on it, never while typing (field editor is an `NSText`), and keys it
  does not use continue to the focused control.

### Iteration 15 — upgrade security, list keys
- "Upgrade" is not a new pipeline: it is a password change where the new password is the old
  one. `PasswordChanging` takes `to: String?` (`nil` = keep), and the service returns the
  password that actually worked from `PasswordCandidates.attempt`, so a *saved* password can be
  kept without the UI ever seeing it. One sheet serves both, switched by a "Keep the current
  password" toggle.
- `SecurityLevel` became `Comparable` (by iteration cost), which made the rule a one-liner:
  `FileItem.isWeaker(than:)`. An unknown level makes no claim either way.
- The Space-only monitor grew into `ListKeyMonitor` + a small `ListKey` enum (Space, ↑, ↓, ⌫/⌦).
  The "never while typing" rule matters more now: ⌫ in the password field must stay ⌫. Keys
  the list does not use (e.g. arrows with an empty list) still reach the focused control.
- Selection movement and "remove and select the neighbour" are view-model methods with tests;
  the view only maps keys to them and keeps the selection scrolled into view.

### Iteration 16 — accessibility, file split
- `FileListView.swift` had reached ~310 lines with the list plus five row types. `FileRowView` and
  its private badges moved to their own file; the list file is back to the list and its wiring.
- VoiceOver: the row's name/badge cluster is one element whose label is
  `FileItem.accessibilitySummary` — a pure, tested, localised string — instead of a trail of
  "lock fill, image, shield…". Icon-only buttons got labels; purely decorative icons and status
  glyphs already covered by the summary are hidden.
- The context-menu items are built once (`menuItems`) and exposed both as the context menu and
  as `accessibilityActions`, so the two can never disagree.
- Reduce Motion: no slide-in, spring or drop-zone zoom, and selection scrolling jumps instead of
  animating. Opacity fades stay, which Apple's guidance treats as safe.

### Iteration 17 — password auto-clear
- Split by testability: the *policy* (idle timeout, what counts as use, what a lock does) lives in
  `EncryptionViewModel` with an injected clock (`now: () -> Date`), so tests move time forward
  instead of sleeping. The *mechanism* — a timer plus sleep / screen-lock / user-switch
  notifications — is `SystemActivityMonitor`, a thin AppKit adapter with no decisions in it.
- "Use" means typing in either field or starting a run; a run in progress holds its own copy of
  the password (taken by `makeSettings`), so clearing the fields never disturbs it.
- A lock also closes the change-password sheet, but only when the view model reports it cleared
  (`systemDidLock() -> Bool`), so "Never" really means never everywhere.
- Persistence bug avoided: `UserDefaults.integer(forKey:)` reads a missing key as 0, which is
  `.never` here; the store reads `object(forKey:)` so the default stays 5 minutes. Tested.
- The monitor is owned by `AppDelegate` and started from the window's `onAppear` — same pattern
  as `FileOpenQueue`, and idempotent if the window reappears.

### Iteration 18 — memory hygiene, threat model
- The derived key was zeroed with a plain loop *after* a successful derivation only: the optimiser
  may delete such dead stores, and the failure path skipped it entirely. The password's UTF-8
  copy was never wiped. Both now go through `SecureWipe.wipe` (`memset_s`, which may not be
  elided) in a single `defer` placed before any early exit.
- Honesty over false comfort: Swift `String`s cannot be wiped, so SECURITY.md says so and
  explains the mitigations actually in place (auto-clear, short-lived buffers, CryptoKit keys).
- Writing the threat model surfaced a real leak — ciphertext length reveals plaintext size — now
  on the backlog as optional padding in a future format version, rather than silently ignored.
- CI note: one run was cancelled by GitHub ("job not acquired by runner", macOS capacity), not by
  a test; it was re-run rather than treated as green.

### Iteration 19 — batch upgrade as a real run
- Rejected a separate batch model with its own progress UI: it would have needed a second
  "busy" flag that Start, preview and the change-password sheet all had to respect. Instead the
  upgrade is a run of `EncryptionViewModel`, so `isProcessing`, Cancel and the per-row progress
  ring come for free and nothing can run concurrently on the same files.
- `run(_:work:)` gained two outcome mappings (`whenDone`, `whenCancelled`) rather than a copy:
  an upgrade leaves the file encrypted where it was, so rows go back to *pending* (still ready to
  decrypt) and `refreshInspection` updates their badge.
- `PasswordChanging` now takes `progress` and forwards cancellation into its detached task (it
  previously ignored Cancel); the core already checks cancellation per chunk and cleans up.
- One `PasswordChangeService` instance is shared by the sheet and the batch run (composition root).
- CI: runs for superseded commits are cancelled (macOS capacity was causing 15-minute queues),
  a job timeout bounds hangs, and actions moved off the deprecated Node 20 runtime.

### Iteration 20 — upgrade runs report how they went
- Upgraded rows return to *pending*, so the row status can no longer tell a success from a
  cancellation. Rather than reading status back, `run(_:work:)` now returns a `RunOutcome`
  (`succeeded` / `failed` / `cancelled`) — the caller learns the result from the work itself.
- `BatchSummary.record(_:as:)` folds an outcome into the summary with a key path for the success
  counter, so the upgrade loop stays three lines and the counting is unit-tested on its own.
- Files skipped after Cancel are counted as cancelled, matching how encryption runs report them.
- `upgraded` is a separate counter (not folded into `encrypted`): the user did not encrypt new
  files, and "2 files encrypted" after an upgrade would read as if copies had been made.

### Iteration 21 — one size formatter, locale-aware
- Three call sites (row size, preview sheet, the core's "too large to preview" error) each called
  `ByteCountFormatter` directly. They now go through `ByteSize.format(_:locale:)` in the core,
  so the style is defined once and the locale can be injected — which is what makes the
  Persian-digits behaviour testable on CI without switching the runner's language.
- It uses `ByteCountFormatStyle` rather than the legacy formatter: the latter has no locale
  parameter at all, so it could only ever be tested in whatever locale the machine runs.
- The default stays `.autoupdatingCurrent`: the app's language choice already sets
  `AppleLanguages`, so the current locale is Persian after the relaunch and no plumbing is needed.
- The `UInt64` preview limit is converted with `Int64(clamping:)` instead of a trapping init.
- What remains of the Persian item is a manual RTL pass on a real Mac, kept in the backlog.

### Iteration 22 — size padding as format v2
- Padding is a `ByteSource` decorator (`PaddedByteSource`) in front of the existing pipeline,
  so chunking, sealing, archives and progress needed no changes on the encrypting side.
- Padmé (`SizePadding`) instead of fixed buckets: power-of-two buckets cost up to 100% of disk,
  Padmé stays under 12% while still collapsing nearby sizes into one; 1 KB floor for tiny files.
- The padding length lives in the *encrypted* metadata as an optional field that is omitted
  when absent, so unpadded files are still byte-for-byte v1 and remain readable by old builds.
  Padded files are v2 so an old build reports "unsupported version" rather than "damaged".
- The header is authenticated as AAD, and the container rejects a header/metadata disagreement
  about padding, plus overflowing sizes from a forged metadata record (`storedByteCount` is optional).
- `OpenedContainer` trims at `originalByteCount` and checks the *stored* total at the final
  record; consumers (`DecryptingByteSource`, archive extraction) never see padding.
- `PasswordChanger` keeps a padded file padded — a password change or upgrade must not quietly
  reveal a size the user chose to hide.
- Review: a `%` in a SwiftUI help string would be read as a format specifier by the
  localized-string lookup, so the help text spells out "percent".

### Iteration 23 — multi-selection and group password change
- Selection is now a set plus a *focused* row. Keyboard navigation, preview (Space/⌘Y) and the
  scroll-into-view still follow the focus, so single-selection behaviour is unchanged and
  `PreviewCoordinator` needed no edits. `selectedItemID` became `private(set)`: the set and the
  focus can only change together, through `select(_:extending:)`, `moveSelection` and `focus`.
- The row decides nothing about groups: `passwordChangeGroup(for:)` in the view model answers
  "which files does this action apply to" (the selected, ready, encrypted files — or just the
  clicked one when it is outside the selection), and is unit-tested without any view.
- `ChangePasswordModel` went from one `target` to `targets`. Files are changed one after another
  through the same `PasswordChanging` service; a failure no longer aborts the rest, each success
  refreshes its row immediately, and the sheet stays open with only the files that failed.
- Upgrade-in-place stays per file from the row menu; upgrading many files is already the
  "Upgrade N Weaker Files" run, so the group path is only for real password changes.

### Iteration 24 — verify integrity (first 5-hour iteration)
- The backlog was empty, so new feature items were added: armored text encryption, a Finder
  Services entry and an optional keyfile second factor.
- Verify reuses three existing pieces rather than adding a mode: the core's `FileDecryptor.verify`,
  `PasswordCandidates` (saved password first, then the typed one), and the view model's `run`
  with `whenDone: .pending` — the same mapping the upgrade run uses, so the row shows progress
  and a damaged or wrongly-locked file is marked failed with the reason.
- `runInBackground` became generic over its result instead of a second copy for
  `VerifiedFileInfo`; `VerifiedFileInfo` gained a public initializer so test doubles can make one.
- The report is a small value type (`VerificationReport`) so its text is testable; the view only
  binds it to an alert.

### Iteration 25 — encrypted text blocks
- No second crypto format: a text block *is* a `.pxenc` container (base64 between BEGIN/END
  markers), so it gets the same KDF, AES-GCM records and tamper detection, and a saved block
  can even be decrypted as a file. `TextArmor` (pure, string ↔ bytes) is separate from
  `TextEncryptor` (crypto), and each is tested on its own.
- Text is always size-padded: without it the block length gives away the message length,
  which for short answers is the whole secret. Padmé's 1 KB floor makes short messages equal.
- The engine streams through files, so `TextEncryptor` uses a private (0700) scratch folder
  that only ever holds ciphertext and is removed before returning; a new in-memory
  `DataByteSource` feeds the plaintext in. Refactoring the pipeline onto an output protocol
  was considered and deferred — it would touch atomic writing for one small caller.
- The sheet decides encrypt vs decrypt from the input (a pasted block ⇒ decrypt), so there is
  no mode switch to get wrong. It is cleared on Done and, like every password field, when the
  Mac locks (following the auto-clear preference).

### Iteration 26 — Services menu
- Two entries instead of the planned one: Finder files go to the queue (the queue already
  tells encrypt from decrypt), and selected text anywhere — e.g. a block in Mail — opens the
  text sheet, which makes last iteration's feature reachable without copy and paste.
- `FileOpenQueue` became a generic `DeliveryQueue<Element>` (with `FileOpenQueue` as an alias),
  so text from a Services request that arrives before the window exists is buffered the same
  way as files from Finder, with the same "delivered exactly once" tests.
- `ServicesProvider` keeps the Objective-C entry points two lines long; the logic sits in
  `receiveFiles`/`receiveText`, tested with private pasteboards (`NSPasteboard.withUniqueName`).
- Info.plist and code are checked against each other in a test (every `NSMessage` has a
  handler, every menu title has a Persian translation in `ServicesMenu.strings`), and CI now
  lints Info.plist and every `.strings` table, not just `Localizable.strings`.
- A received text never runs by itself; it is shown in the sheet so the user decides.

### Iteration 27 — keyfile engine (format v3)
- The keyfile is a property of key derivation, so it lives there: `KeyfileKeyDeriver` wraps the
  PBKDF2 deriver and mixes the keyfile digest in with HKDF. Encryptor, decryptor, archives,
  verification and password changes needed no new parameters — they already take a
  `KeyDeriving`, and the deriver now also says which algorithm new headers record.
- Versions instead of flags, as in v2: v3 headers (same 35-byte layout) carry the keyfile
  algorithm id, so older builds say "unsupported version" rather than "wrong password". With a
  third case, padding moved from "implied by the version" to "recorded in the authenticated
  metadata", checked per version by `permitsPadding` (v1 never, v2 always, v3 either way).
- The header parser rejects any version/algorithm mismatch, so a v1/v2 file cannot be made to
  require a keyfile, nor a v3 file to drop it.
- Errors are specific: no keyfile given → `keyfileRequired` (before spending time on PBKDF2);
  an empty or unreadable keyfile → `invalidKeyfile`. A wrong keyfile is indistinguishable from
  a wrong password by design.
- A keyfile deriver still opens files that never needed one, so selecting a keyfile cannot
  lock the user out of older files in the same batch.
- The UI (choosing/creating keyfiles, asking for one) is split into the next iteration.

### Iteration 28 — keyfile in the app
- One choice per session, like the password: `EncryptionViewModel.keyfile` feeds runs,
  archives, verification and previews, and is wiped by the same idle/lock auto-clear. Only the
  digest is held; the path is kept just to show the file's name.
- `FileProcessingService`'s workflow factory now takes `(SecurityLevel, Keyfile?)`, and the core's
  `keyDeriver(keyfile:)` is the one place that picks the deriver, so the app never builds
  `KeyfileKeyDeriver` itself. Verify now goes through the workflow too (it bypassed it before).
- `FilePreviewService` lost its injected decryptor: the decryptor depends on the keyfile of
  each request, and no test injected one.
- Inspection reports `requiresKeyfile` from the header, so rows show a key badge (and VoiceOver
  says "needs a keyfile") and the panel hints when pending files cannot open yet.
- Created keyfiles are written with an exclusive create (never over an existing file; `.atomic`
  cannot be combined with that in Foundation and crashed the first CI run), readable by the user
  only (0600), and the save panel tells the user to keep a backup.
- Not yet covered: changing passwords and text blocks with a keyfile — added to the backlog
  rather than half-wired, since the sheet's "keep the current password" flow needs thought.

### Iteration 29 — keyfile everywhere
- The rule "a password change never adds or drops a keyfile" lives in the core as
  `PasswordChanger.keyDeriver(preservingRequirementOf:keyfile:base:)`: a v3 file needs the keyfile
  (`keyfileRequired` otherwise), a password-only file stays password-only even if one is chosen.
  Doing it silently the other way would lock people out of files they share.
- `PasswordChangeService`'s factory now takes the deriver, so the service builds one per file
  from an injected base deriver; the tests pass a fast base deriver instead of rebuilding changers.
- `ChangePasswordModel` holds the keyfile it was opened with (from the main window) and blocks
  submit with a hint when a selected file needs one that is not chosen. Upgrades pass the keyfile.
- Text blocks follow the main window's keyfile through a provider closure rather than a copy,
  so choosing or clearing it (including the idle auto-clear) takes effect without extra wiring.
- `keyDeriver(keyfile:)` is now written with `Optional.map`; behaviour unchanged.
- Next: an explicit "add/remove keyfile" action, since preserving the requirement is now the only path.

### Iteration 30 — remember where the keyfile is
- Opt-in and off by default. `PreferencesStore` keeps a bookmark and the file's name, never its
  contents or digest: one click reads the file again, so the keyfile still has to exist and the
  idle/lock auto-clear still forgets the chosen keyfile itself.
- Bookmarks follow a move or rename on the same volume. Resolution uses `.withoutMounting` and
  keeps the bookmark when it fails, so a keyfile on an unplugged USB stick works again once it is
  back; the name stored next to it lets the button say what it is looking for.
- Switching the setting off deletes the bookmark in `PreferencesStore.save`, the single place
  preferences are written, so no code path can leave a stale location behind.
- Review fix: the main window did not observe `PreferencesModel`, so a change in the Settings
  window (e.g. "One archive") could show up in the action bar only after something else redrew
  it. The view model now forwards the preferences' `objectWillChange`.

### Iteration 31 — add or remove a keyfile
- Core: `KeyfileChange` (keep / add / remove) and `PasswordChanger.keyDerivers(for:keyfile:change:base:)`
  replace the single "preserve the requirement" deriver. It returns the deriver that opens the
  file and the one that re-locks it; `.keep` is still the default, so a selected keyfile is never
  added by surprise.
- `PasswordChanger` verified the new copy with its *decryptor*, which silently assumed both sides
  use the same key. The staged copy is now verified with the encryptor's own deriver
  (`FileEncryptor.keyDeriver` became internal for that), which is what makes add/remove possible.
- Refactor: `PasswordChanging.changePassword` had grown to eight parameters. They are now one
  `PasswordChange` value; the upgrade run and the sheet build it, the fake records it, and the
  service tests read like the scenario they describe.
- The sheet offers only the choices that make sense for its files (add needs a chosen keyfile and
  a file without one; remove needs a file with one). Combined with "Keep the current password" it
  changes only the keyfile, and the title and button say "Change Keyfile".
- Padding survives both directions (tested), since the changer keeps `isPadded` from the source.

### Iteration 32 — PDF and audio previews
- `FilePreview.classify` gained `.pdf(PDFDocument)` and `.audio(AVAudioPlayer)`. Both are built
  from the decrypted `Data`, so the "nothing is written to disk" promise of the preview holds.
  A PDF is also recognised by its `%PDF-` signature, for files whose name was hidden.
- The player is created during classification: data that does not play falls through to
  "no preview" instead of showing a dead play button. The sheet stops it on close.
- New views live in `Views/Components/MediaPreviews.swift`; `PreviewSheet` only switches on
  the content kind. Times are joined, not interpolated, to keep bidi marks out of RTL text.
- Backlog correction: "pick the output folder from the action bar" was already there
  (`ActionBar` shows `OutputFolderRow`), so the item was dropped. For the same reason the
  action bar did redraw on Settings changes through its `@EnvironmentObject`; the forwarding
  added in iteration 30 still matters for views that only observe the view model.
- Tests build a one-page PDF with Core Graphics and a silent WAV byte by byte, so no fixtures
  are needed.

### Iteration 33 — video preview, keyfile names on rows
- `InMemoryVideo` gives AVFoundation a `pxenc-memory:` URL it cannot open itself, so every
  read goes through `AVAssetResourceLoaderDelegate`: content type and length first, then byte
  ranges answered from the decrypted `Data` in 1 MB slices. The range arithmetic is two pure
  static functions with their own tests; the delegate only wires them to the request objects.
- Whether a movie really plays is only known asynchronously (`asset.load(.isPlayable)`), so
  `VideoPreview` shows a spinner, then the player or an explanation — classification stays
  synchronous and only checks the type.
- Rows remember, in memory only, the *name* of the keyfile that opened them (verify, preview,
  successful upgrade or password change). Manual keyfile switching keeps the names, since that
  is when they help tell keyfiles apart; the idle/lock auto-clear wipes them with the password.
- `PreviewModel` reports success through `onPreviewed`, like `ChangePasswordModel`'s
  `onPasswordChanged`; the composition root connects both to `EncryptionViewModel.noteOpened`,
  so the three models still do not know each other.
- The old "binary .mov is unsupported" test assumed movies had no preview; it now uses a zip.

### Iteration 34 — clipboard hygiene, find in preview, `pxenc`
- `SensitiveClipboard` replaces three copies of "clear the pasteboard, set a string" in views.
  It marks secrets with `org.nspasteboard.ConcealedType` and clears them after 60 s only if the
  pasteboard's `changeCount` is still its own, so something the user copied later is never
  wiped. The pasteboard and the scheduler are injected; tests drive both with fakes.
- Encrypted text blocks are copied with `sensitive: false`: they are meant to be pasted later.
- The text preview is an `NSTextView` (find bar, incremental search) whose `copy(_:)` routes
  through the same guard. It handles ⌘F itself, so it does not depend on the menu bar.
- `pxenc` is split like the app: `PXEncCLI` holds a pure `ArgumentParser` (every usage error is
  tested) and a `CommandRunner` with injected password readers, output sinks and key deriver;
  the `pxenc` target is a 20-line `main.swift`. Tests run real encrypt → verify → info →
  decrypt round trips in a temp folder, including keyfiles, partial failures and exit codes.
- Passwords at the terminal use `readpassphrase` without echo and the buffer is wiped with
  `memset_s`; `--password-stdin` is the scriptable path, so passwords never go in arguments
  (visible in `ps`).
- `build-app.sh` copies the tool to `Contents/Helpers/pxenc`, and CI runs it (`--version`) from
  the packaged app.
- CI caught two slips: a protocol named `Pasteboard` clashed with a framework type in the test
  target (now `PasteboardWriting`), and relative paths resolved next to the working folder
  instead of in it when its URL lacked a trailing slash; the runner now normalises it, with a test.

### Iteration 35 — `pxenc` archives and progress
- `--archive <name>` reuses the core's `FileCollector` (same hidden-file and package rules as
  the app) and `FileEncryptor.encryptBundle`, so a CLI archive and an app archive are the same
  thing. A folder without `--archive` fails with a message that names the option.
- `ProgressDisplay` draws one self-overwriting line (`\r` + erase-to-end) and redraws only when
  the whole percentage changes; `finish()` clears it before each result line, also on failure.
  It writes through an injected closure, so the tests assert the exact terminal output.
- `main` turns progress on only when standard error is a terminal, so pipes and logs stay clean.
- Noticed while testing: archive entries are stored by file name only, so a folder's inner
  structure is flattened (the extractor already de-duplicates names). Added to the backlog —
  it needs a format change, which deserves its own iteration.

### Iteration 36 — folders inside archives, zsh completion
- Bundle format v2: an entry name may be a relative path. `BundleArchive.entryPaths(for:)`
  makes paths relative to the deepest folder containing every file, so a dropped folder keeps
  its inside and loose files stay flat — no API change, so the app's "One archive" and `pxenc
  --archive` both gained it. Like the container header, v2 is written only when a subfolder is
  present; flat archives stay v1 and keep opening in older builds.
- Safety: every v2 path component goes through `FileNameSanitizer`, so `..`, `.`, empty and
  absolute components are rejected before anything is created (tested with five hostile names).
  v1 keeps its old "last component only" rule.
- The extractor's `entrySize` state now carries the destination folder, so subfolders are
  created exactly when an entry starts, inside the extraction folder only.
- One test changed meaning: two `note.txt` from different folders used to become `note.txt` and
  `note 2.txt`; they now keep their folders, which is what the user had.
- `pxenc completion zsh` is generated from the same command and option tables the parser uses
  (`CaseIterable` plus `isAllowed(for:)`), so completion can never offer an option a command
  rejects; a test checks exactly that for `info`.

### Iteration 37 — list and partly restore archives
- Refactor: `BundleExtractor` was a parser and a file writer in one. It is now a `BundleParser`
  state machine that reports entries to a `BundleEntrySink`; `BundleExtractor` writes files
  (optionally only a selection) and `BundleLister` only records paths and sizes. Sanitising stays
  in the parser, so no sink can receive an unsafe path.
- `FileDecryptor.listArchive` and `decrypt(…, selection:)` read the whole archive either way,
  so a listing or a partial restore of a tampered archive fails instead of returning partial
  truth. A selection that matches nothing throws `noMatchingEntries` inside the atomic folder
  writer, so no empty folder is left behind; selections on single files throw `notAnArchive`.
- `ArchiveEntry.isSelected(by:)` matches whole path components only: "Day 1" selects
  "Day 1/a.jpg", "Day" does not.
- `pxenc list` aligns sizes so paths line up; `--only` is repeatable, trims slashes and is
  offered by the zsh completion (also generated, so it appeared there without extra work).

### Iteration 38 — browse archives in the preview sheet
- `FileDecryptor.openForPreview` returns a `PreviewContent`: the in-memory bytes for a single
  file, or the entry list for an archive (read through `BundleLister`, nothing written). It
  shares one `readIntoMemory` helper with `decryptInMemory`, so the size limit lives in one place.
- `FilePreviewing` gained `extract(_:selection:into:…)`; both calls go through one private
  `withPassword` helper that tries the typed and then the saved password off the main actor,
  instead of two copies of that dance.
- `PreviewModel` keeps the archive's URL, password and keyfile only while its sheet is shown:
  `preview = nil` (closing, or `dismiss()`) forgets them, and a new preview replaces them first.
- Review fix: the preview sheet stayed open after the Mac locked even with auto-clear on; the
  lock handler now calls `previewModel.dismiss()` like the other sheets.
- `ArchivePreview` is a plain `List` with selection (⌘-click, ⌘A, "Select All"), an
  `NSOpenPanel` for the destination and "Show in Finder" once done.

### Iteration 39 — open one file of an archive, `--stdout`
- Core: `BundleEntryReader` is a third `BundleEntrySink` that forwards the bytes of one entry
  (exact path, first match) and checks a size limit before the first byte. `FileDecryptor`
  builds `openEntryForPreview` (into memory) and `streamPlaintext(…, entryPath:, to:)` (to any
  consumer) on one private `readPlaintext`, so archive and single-file handling, the
  `notAnArchive`/`archiveEntryRequired`/`noMatchingEntries` rules and the limit live in one place.
- The whole archive is still read after the entry was found: stopping early would skip the
  end-of-stream check, so a truncated archive could preview without complaint.
- Streaming hands on authenticated records, but truncation only shows at the end; the doc
  comment says so, and the CLI turns that into exit status 1 so `&&` chains stay safe.
- CLI: `--stdout` is validated in one place (one file, no `--output`, at most one `--only`);
  `CommandRunner` takes a raw-bytes `writeOutput` sink so result lines never mix with the data,
  and tests capture it like `print`.
- App: the archive sheet shows a chosen file in place of its list ("Back" or ⌘[ returns),
  instead of stacking a second sheet. `PreviewModel` drops the entry when the archive is
  forgotten, and ignores a result that arrives after the sheet closed.

### Iteration 40 — copy from previews, encrypt from a pipe
- The container writes the exact size in its metadata before the first data record, so a
  pipe cannot be streamed straight through. `FileEncryptor.encrypt(data:named:…)` takes the
  complete bytes and reuses the existing `DataByteSource` (already used for text); the CLI
  reads standard input to the end first. Documented rather than hidden: big pipes use memory.
- The stored name must already be a clean single component (the sanitiser's result has to
  equal the input) and must not end in `.pxbundle`, which would decrypt as a broken archive.
- CLI rules for `-` sit in one `validateStandardInput` next to `validateStandardOutput`: it
  stands alone, needs `--name`, and refuses `--password-stdin` because standard input carries
  the data (the terminal reader uses /dev/tty, so piping and typing a password work together).
  `CommandRunner` gains a `readInput` closure, injected in tests like `writeOutput`.
- App: the text preview's "Copy" goes through `SensitiveClipboard`, the same path as ⌘C in the
  text view, so both are concealed and cleared after a minute.

### Iteration 41 — save from previews, decrypt from a pipe
- `OpenedContainer` only ever read front to back, so it now opens from any `FileHandle`
  (the URL initialiser became a convenience one). `FileDecryptor` gained
  `decrypt(reading:…)` and `streamPlaintext(reading:…)`; both share the existing private
  bodies, which now take an opened container instead of a URL, so the archive and
  single-file rules are not duplicated. A core test feeds a real `Pipe` from another thread.
- The container closes its handle on every failure path, including the empty-password check
  that used to run before the handle existed.
- CLI: `validateStandardInput` now serves `encrypt -` and `decrypt -` (only encrypting needs
  `--name`). `CommandRunner` takes a `pipedInput` handle factory instead of a "read all"
  closure, so tests can pass a file handle and decrypting streams instead of buffering.
- App: `FilePreview` keeps the decrypted bytes it was built from (it already held them as an
  image, text or player), so "Save As…" writes exactly what is on screen without decrypting
  again. Archive listings carry no bytes, and the button is hidden for them.

### Iteration 42 — drag out of previews, pipes for verify and list
- Refactor: last iteration's `decrypt(reading:)` / `streamPlaintext(reading:)` pairs would
  have doubled again for verify and list. `FileDecryptor` now takes an `EncryptedSource`
  (`.file(URL)` or `.handle(FileHandle)`) in its four reading operations; the `fileAt:`
  methods stay as one-line wrappers so the app is untouched, and one private `open` makes the
  container. The CLI's three commands lost their "-" special cases: `forEachSource` hands each
  command a source, a URL for placing output and a display name ("standard input" for "-").
- The drag handle uses `NSFilePromiseProvider`: Finder or Mail names the destination and the
  bytes are written there directly. A URL-based `NSItemProvider` (as the file list uses) would
  have needed the plaintext in a temporary file first. The promise's delegate is held by the
  view because the provider only keeps it weakly; its write logic is tested without a drag.

### Iteration 43 — open previews in other apps, `info -`
- Other apps can only open files, so "Open in Default App" is the one feature that writes
  plaintext without the person choosing where. `OpenedCopyStore` keeps that in one place:
  owner-only folder (0700) in the per-user temp folder, one subfolder per copy (0700, file
  0600) so names never clash, and a single `removeAll`. It runs when the Mac locks (following
  the auto-clear setting like the rest of the lock handling), when the app quits, and at
  launch, which catches crashes and force-quits. Copies are not deleted when the sheet closes:
  QuickTime and others keep reading the file while it is open.
- `PreviewModel` gets the store and an `openFile` closure injected, so tests check the copy
  and the hand-off without launching anything. The three header actions became icon-only
  buttons with tooltips and shortcuts (⇧⌘O, ⇧⌘S), so the file name keeps its room.
- `EncryptedFileInspector.header(in:)` takes an `EncryptedSource` like the decryptor does,
  so `info` joined `forEachSource` and "-" validation now applies to every command alike.

### Fix — Persian did not stick under `swift run`
- Reported: choosing Persian, quitting and reopening with `swift run ProEncrypter` stayed in
  English. The choice was saved; the string tables were missing. `build-app.sh` copies
  `Resources/Localization/*.lproj` into the `.app`, and a bare `swift run` binary has no
  bundle to hold them, so every lookup falls back to the English keys.
- `scripts/run-app.sh` builds and opens the real app in one step and is now the documented
  way to run it; the README says what `swift run` lacks. Settings checks
  `LanguageStore.hasTranslations(for:)` (is there a `Localizable.strings` for that language in
  the running bundle?) and, when not, says so in English instead of silently doing nothing.

### Iteration 44 — release pipeline, iPhone groundwork
- Releases: `release.yml` runs when a GitHub Release is published (the session cannot push
  tags, so the release is created through the API, which creates the tag on GitHub). It tests,
  builds the tag, checks that the app's and `pxenc`'s versions equal the tag, and attaches the
  zipped app, the `pxenc` binary and SHA-256 sums. Notes live in `docs/releases/<tag>.md`.
- iOS: the engine imported only Foundation, CryptoKit, CommonCrypto and Security, so declaring
  iOS 16 was all it needed. `Package.swift` reads `PROENCRYPTER_CORE_ONLY` to drop the Mac
  targets, because xcodebuild resolves the whole package for the chosen destination; the new
  `ios-core` CI job tests the engine in a simulator it picks from what the runner has.
- The rest is planned in docs/iOS.md: one shared module with the view models, behind small
  platform protocols, then a thin iPhone app on top.

### Iteration 45 — shared app code for the iPhone
- A separate `ProEncrypterKit` module would have required `public` on every type and member the
  views touch (hundreds) for no gain inside one repository. Instead the 21 platform-neutral files
  moved to `ProEncrypterApp/Shared/` and are compiled into each app directly. Core-only mode
  declares that folder as a `ProEncrypterShared` target, so the `ios-core` CI job builds it for an
  iOS simulator; a Mac-only type slipping into it now fails CI instead of the iPhone build later.
- Three seams made the folder platform-neutral: the `BatchCompletionNotifying` protocol moved in
  while `SystemBatchNotifier` (NSSound, notifications) stayed Mac-side; `PreviewModel` lost its
  `NSWorkspace` default (`openFile` is now required, the composition root passes it); previews
  hold a `PlatformImage`. `EncryptionViewModel`'s notifier is required too, so no build of the
  shared code silently picks a Mac default; every test already passed a recorder.

### Iteration 46 — the iPhone app
- `iOS/project.yml` (XcodeGen) describes the app; no `.xcodeproj` is committed. The target
  compiles `ProEncrypterApp/Shared` plus nine iPhone files and links `EncryptionCore` from the
  root package, so the iPhone runs the same view models as the Mac: only the composition root,
  the screens, a haptic `BatchCompletionNotifying` and a UIKit share sheet are new.
- Files picked on iOS belong to other apps and are often readable only briefly, so the new
  shared `ImportedFileStore` copies them into an owner-only folder first (tested on the Mac like
  `OpenedCopyStore`), and results go to the app's Documents folder, which the Files app shows.
  Both private folders are emptied at launch; the imports also when the queue is cleared.
- "Open in Default App" maps to the share sheet through the existing `openFile` seam: no change
  to `PreviewModel`. Leaving the app is treated like locking the Mac (same auto-clear rule), so
  passwords and previews are gone before the app-switcher snapshot.
- The share sheet is presented from UIKit on the top view controller instead of a SwiftUI
  `.sheet` per screen: it is needed from the main list and from inside the preview sheet, and
  SwiftUI cannot present a second sheet from the first one's parent.
- Text copied on the phone (generated passwords, decrypted text) is local-only and expires after
  two minutes, the iOS counterpart of the Mac's concealed clipboard.
- CI: the `ios-core` job now also installs XcodeGen, generates the project and builds the app,
  unsigned, for the simulator.

### Iteration 47 — iPhone keyfiles, opening files from other apps
- Keyfiles on the phone: choose any file, or create a random one in Documents (the share sheet
  opens at once so a backup can be saved elsewhere). `useKeyfile(at:)` in the shared view model
  now opens the security scope itself, the one change a picked iOS file needs; on the Mac the
  call is a no-op.
- One file picker per screen: SwiftUI on iOS 16 is unreliable with a `fileImporter` inside a list
  row, so the keyfile row asks the Files screen's picker, which remembers what it is picking for
  in its own state (the presentation flag can be reset before the result arrives).
- The app declares the `.pxenc` type (owner) and any file (alternate), so tapping an encrypted
  file in Files or "Open in ProEncrypter" from Mail adds it to the queue through the same
  `ImportedFileStore` copy as picked files. Only the app's own `Documents/Inbox` copy is deleted
  afterwards; a file opened in place is never touched.
- Review: the Documents path was computed in four files; it now lives in `PhoneFolders`.

### Iteration 48 — Share extension
- "ProEncrypter" now appears in the share sheet of Photos, Files, Mail and other apps (files,
  photos and videos, up to 20). The extension runs the app's own `EncryptionViewModel`, so the
  password rules, confirmation, progress, `.pxenc` decryption and errors are identical.
- No App Group: results are written to the extension's own temporary folder and leave through
  "Save to Files" (`UIDocumentPickerViewController` exporting a copy) or the share sheet; both
  temporary folders are deleted on Done or Cancel. App Groups would need a paid developer
  account and a shared container that outlives the sheet, for no gain here.
- Shared items arrive under temporary names: `ImportedFileStore.importCopy(of:named:)` takes
  the name the sharing app suggests (only its last component, so it cannot leave its folder) and
  `ImportedFileStore.name(suggested:for:)` keeps the file's extension; both are unit-tested.
- Review: the views both targets show (file row, password fields, haptics) moved to
  `iOS/Common`; the Files screen's section composes the shared fields with its keyfile row. The
  extension's code stays free of `UIApplication.shared`, which extensions may not use.

### Iteration 49 — Face ID for saved passwords, iPad layout
- `KeychainPasswordVault(requiresUserPresence:)`: on the iPhone new items carry a
  `SecAccessControl` with `.userPresence` (this device only, while unlocked), so iOS itself asks
  for Face ID, Touch ID or the passcode whenever a saved password is read; nothing in the view
  models changed. Checking whether a password exists reads attributes only and never prompts.
  Replacing a protected item deletes and re-adds it instead of updating, which would prompt.
- The Mac keeps the plain item: `.userPresence` needs the data-protection Keychain, which an
  ad-hoc-signed build cannot use. The attribute choice is a static function, so the rule
  "access control instead of accessibility, never both" is unit-tested on the Mac.
- iPad: in a regular-width window the Files screen shows the list and a 380-point password
  panel side by side; the iPhone keeps one list. The sections became small computed views
  (`filesSection`, `controls`) shared by both layouts instead of one long `body`.

### Iteration 50 — the iPhone speaks Persian
- The iPhone app and the Share extension bundle the Mac's `Resources/Localization` tables
  (without the Mac-only Services menu), so there is still one string table per language; 49
  iPhone strings were added to the Persian table. iOS offers the app's language in Settings ›
  ProEncrypter › Language as soon as a bundle has two localizations, so no in-app switcher.
- Bug class removed: `Text(flag ? "A" : "B")` produces a `String`, which SwiftUI shows verbatim,
  never translated. The five such places now pick between two `Text`s or `LocalizedStringKey`s,
  and the file row joins a translated word with a verbatim size instead of using a key built
  from two variables.
- New guard: `LocalizationTests` scans every Swift file under `iOS/` for fixed labels (`Text`,
  `Button`, `Label`, `Section`, …) and fails on any without a Persian entry. CI also checks that
  the built app and its extension contain `fa.lproj/Localizable.strings`.

### Iteration 51 — Persian Face ID prompt, opened copies go sooner
- iOS reads the Face ID prompt from Info.plist, so it is translated in `InfoPlist.strings`, kept
  under `iOS/Localization` (the Mac bundle has its own Info.plist). A test checks both languages
  parse and carry the prompt; CI checks the Persian file is in the built app. The app name
  stays "ProEncrypter" in both languages.
- "Delete opened copies when the preview closes": a new preference, read by `PreviewModel`
  through an injected closure each time the preview closes, so the view model stays unaware of
  `PreferencesModel` and a change in Settings applies without rebuilding anything. Off on the
  Mac (Preview or QuickTime may still be editing the copy); always on for the iPhone, where an
  app that receives a shared file copies it first.
- Review: `PreviewModel.preview`'s `didSet` now reads as a guard and two steps instead of one
  line doing two things.

### Iteration 52 — `pxenc info --json`
- `info --json` prints one JSON array for the whole run (also for one file), so scripts parse
  every run the same way. Keys are sorted and unknown values are an explicit `null`; files that
  fail stay on standard error and the exit status is still 1.
- The text line and the JSON object are built from one `InfoReport`, replacing the private
  `describe` function, so the two outputs cannot disagree. What the header says about padding
  moved into the engine as `EncryptedFileHeader.paddingFromHeader` (v1 no, v2 yes, v3 unknown
  without the password), next to the rule that already enforced it, and is unit-tested.
- `--json` is in the parser's option table, so `--help`, the zsh completion and the
  "cannot be used with" errors pick it up without extra code.
- Backlog refilled: iPhone verify and change password, iPad drag and drop, `list --json`.

### Iteration 53 — verify and change password on the iPhone
- Encrypted rows get Verify and Change Password as swipe actions and in the long-press menu.
  Both run through the shared `EncryptionViewModel.verify` and `ChangePasswordModel`, so the
  checks, keyfile handling, Keychain move and failure rules are the Mac's, already tested.
- The queue on the phone holds private copies, so a password change would otherwise stay
  invisible: the iPhone's `onPasswordChanged` also keeps a copy in Documents
  (`PhoneFolders.keepCopy`, under a free name). The Mac changes the file in place, as before.
- Review: the sheet's title rule ("Change Password" / "Upgrade Security" / "Change Keyfile")
  and the keyfile choice texts lived as private helpers in the Mac view; they moved into
  `ChangePasswordModel.title` / `submitTitle` and a shared `KeyfileChange` extension, so both
  platforms say the same thing, and the rule is now unit-tested.
- Leaving the app also closes the Change Password sheet and forgets what was typed in it.

### Iteration 54 — drag and drop on the iPad, `list --json`
- The Files screen accepts dropped files (iPad multitasking, Slide Over, or inside the app),
  with a dashed outline while hovering and the same spinner as Photos imports. Dropped items
  go through the Share extension's loader, which moved to `iOS/Common` and gained `loadAll`,
  so both entry points name, copy and report unreadable items identically.
- `pxenc list --json`: one array, each object the archive's `file` and its `entries` (`path`,
  `byteCount`). The JSON style (pretty, sorted keys, unescaped slashes, always an array) is now
  one `JSONOutput` helper used by `info` and `list`, so the two cannot drift; the report types
  live together in `Reports.swift`.
- Backlog refilled with three new features.

### Iteration 55 — Home Screen quick actions, `encrypt/decrypt --json`
- Quick actions are declared statically in `project.yml` (`UIApplicationShortcutItems`, SF
  Symbol icons) with titles translated in `InfoPlist.strings`. The `type` strings and titles
  live in one platform-neutral `QuickAction` enum, and tests check that the project declares
  exactly those and that every title has a Persian entry, so the plist cannot drift silently.
- UIKit is limited to one small file: an app delegate that only assigns a scene delegate, which
  forwards both cold-launch and running-app actions to `QuickActionInbox`. The inbox keeps the
  action until the root view takes it (once), so SwiftUI owns all navigation; unknown types
  from older builds are reported unhandled to iOS.
- The photo picker gained a programmatic route (`.photosPicker(isPresented:)`) next to the
  menu's `PhotosPicker`, both writing the same selection, so imports stay one code path.
- `pxenc encrypt/decrypt --json`: an `OutputLog` collects results and prints either a line
  each or one array (`inputs`, `output`) at the end, used by single files, archives and piped
  data alike; `--stdout --json` is a usage error since standard output holds the file. Only
  `verify` still rejects `--json` (added to the backlog).
- New app icon: a file whose text turns into cipher cells above a lock, on an indigo-violet
  field of faint cipher "rain". One full-bleed `AppIcon.svg` is the only source:
  `render-icons.js` draws it on the macOS rounded tile for `AppIcon.png` (→ `.icns`) and
  square and opaque into the iPhone asset catalog, so the two can never differ. CI checks the
  iPhone app contains the compiled icon.

### Iteration 56 — files as text blocks
- A text block was already a whole `.pxenc` container in base64, so a small encrypted file
  needs no new format: `TextArmor.block(forEncryptedFileAt:)` wraps its bytes unchanged
  (password, keyfile and hidden name all kept) and `saveBlock` writes them back, refusing
  anything without a valid header and never overwriting. 1 MB is the limit, checked from the
  file size before reading.
- The text window tells the two kinds of block apart after decryption: a block whose stored
  name is not `message.txt` raises `textBlockHoldsFile(name:)` instead of showing binary as
  text, and points to "Save as File", which needs no password and puts the file in the queue.
- Rows ask the view model for `encryptedFile(of:)` (an encrypted file waiting, or a finished
  encryption's result), so the Mac menu and the iPhone context menu share one rule. Copying uses
  the plain clipboard on both: a block is ciphertext and must survive until it is pasted.
- Reverse-direction wiring is one `onBlockSaved` closure: the Mac composition root adds the file
  to the queue, the iPhone root view also switches to the Files tab.

### Iteration 57 — disguised text blocks (asked for by the user)
- The idea discussed first was a secret character substitution "only our app knows". It adds
  no security (Kerckhoffs: the app is open source, and the ciphertext is already random), so
  it was built as what it can honestly be: a *disguise*. `BlockStyle` writes the unchanged
  container as a marked block, English words (1 byte per word from a 256-word list), emoji
  (1 byte per emoji, U+1F400…, one stand-in for the single non-emoji code point) or Persian
  letters (5 bits per letter, in word-like groups). SECURITY.md says plainly what it hides.
- Recognition must never mistake ordinary text for a block: a disguise has to make up the
  whole input (whitespace, emoji variation selectors, ZWNJ, Arabic yeh/kaf and punctuation
  tolerated) and decode to a valid clear header. The constant "PXENC" magic is dropped when
  writing and restored when reading, so disguised blocks do not all start alike.
- Messages are now padded to 256 bytes instead of 1 KB (an internal `EncryptionOptions`
  field, files unchanged), so a disguised "yes" is a few hundred words, not a page; lengths
  below 256 bytes are still indistinguishable. Older blocks decrypt as before.
- One detector (`BlockStyle.decoded`) serves mode detection, decryption and Save as File, so
  every path accepts the same inputs. The chosen style is a preference, shown in both text
  windows only while encrypting.
- CI caught a real leak with the new equal-length test: the encrypted metadata is JSON, so its
  length followed the number of digits in the original and padding sizes, and the length of the
  original name — even with "Hide file names" on. Padded files now round the metadata up to 128
  bytes with trailing spaces (valid JSON, so every earlier version still reads it).

### Iteration 58 — last tab, `verify --json`
- The iPhone tab is `@AppStorage` instead of `@State` (a `String` raw value, so it survives the
  app being closed from the switcher, unlike `@SceneStorage`). Quick actions and opened files
  still set the tab after launch, so they win over the remembered one.
- `pxenc verify --json`: `VerifyReport` (`file`, `originalName`, `byteCount`) joins the other
  reports and the shared `JSONOutput`; with it every command accepts `--json`, so the option's
  allow-list collapsed to `true` and the usage text lost its command list.
- Review: `list`, `info` and `verify` each collect reports and print one array, while
  `encrypt`/`decrypt` use `OutputLog`. The three are small and differ in their text form, so
  they stay separate for now; if a fourth appears, generalise `OutputLog` over the report type.

### Iteration 59 — `armor` / `unarmor`, re-styling a result
- `pxenc armor [--style …]` and `pxenc unarmor [-o …]` reuse the core exactly as the app does
  (`TextArmor.block(forEncryptedData:style:)`, `saveBlock`), so the CLI, the Mac and the iPhone
  accept and produce the same blocks. Both work on files and on pipes through the existing
  `forEachSource`; neither takes a password or keyfile, which the option table now states per
  command instead of "everything but info".
- A file-size check before reading keeps `armor`/`unarmor` from loading huge inputs; the cap is
  generous because disguised text costs up to four UTF-8 bytes per encrypted byte.
- In the app, changing the style no longer throws the result away: all styles carry one
  container, so the model re-encodes it, with no KDF and no password. That made the planned
  "copy in another style" menu unnecessary; the backlog item became a drop target instead.

### Iteration 60 — sharing with a person, step 1: My Key
- Chosen by the user over a widget and a drop target. Design: X25519 key agreement from
  CryptoKit (no new dependency). `IdentityKey` wraps the private key and is never shown;
  `PublicKeyCard` is one line, `pxkey1:` + 43 URL-safe base64 characters, so it survives chats
  and links, and is found inside a pasted message. The fingerprint is 80 bits of SHA-256 in
  five groups of four hex digits, short enough to read aloud.
- The private key is stored with the existing `KeychainPasswordVault` under its own service
  (this device only, while unlocked), behind the `PasswordVault` protocol, so `IdentityModel`
  is tested with the in-memory vault. A key that exists but cannot be read is reported and
  never replaced: replacing it would silently lock out every file sent to the old key.
- Step 2 (contacts) will reuse `PublicKeyCard(text:)` for pasting; step 3 will add a
  recipient record to the container format with a new format version.
- Step 2, contacts: a `Contact` keeps the name and the exact `pxkey1:` line; `ContactStore`
  keeps them in `UserDefaults` (public keys are not secret; the fingerprint shown when adding
  and in every row is what guards against a swapped key). `ContactsModel` refuses blank names,
  a key saved twice (naming the existing contact) and the user's own key, and keeps the list
  sorted. Mac: a Contacts section in Settings with an add form; iPhone: Settings › Contacts with
  a paste-first add sheet. QR scanning moved to its own backlog item.

### Iteration 61 — sharing with a person, step 3a: files for a contact
- Format v4 (`x25519Recipient`): the header carries a one-off sender public key; the file key is
  HKDF-SHA256(X25519(sender, recipient), file salt, info + both public keys). Everything after
  the key (AES-GCM records, padding, metadata, archives) is unchanged, so no new code path reads
  the content. `RecipientKeyDeriver` makes one sender key per file; `IdentityKeyDeriver` opens
  v4 files with My Key and hands every older file to the password deriver underneath.
- `FileProcessingService.WorkflowFactory` now takes the `KeyDeriving` instead of a keyfile: the
  service decides which deriver a file needs (recipient, identity, keyfile, password) in two
  small helpers, and the factory only builds the workflow. My Key is read through an injected
  `IdentityProvider`, so tests use throw-away keys instead of the Keychain.
- Recipient files never need a typed password, never save one, and the "Start" gating treats
  them like files with a remembered password. A stranger's copy reports "encrypted for someone
  else's key" instead of "wrong password".
- Review: `IdentityModel.loadOrCreate` became `nonisolated` (it touches only the vault), so the
  background service can use it without hopping to the main actor.

### Iteration 62 — sharing with a person, step 3b: messages for a contact
- The text sheet (Mac) and Text tab (iPhone) get the same "Encrypt for" picker as files. A
  message for a contact needs no password and can use any block style. A pasted block sent to
  My Key hides the password field ("Sent to your key"); `TextEncryptor.isForRecipient` reads
  only the block's clear header to decide.
- `TextEncryptionService` now mirrors `FileProcessingService`: its factory takes the
  `KeyDeriving` and the service picks recipient, identity, keyfile or password. Both share one
  `keychainIdentity` provider instead of two copies of the Keychain lookup.
- Review: the picker was written twice (files, Mac and iPhone); it is now one `RecipientPicker`
  in `Shared/Views`, used in four places. Changing the recipient clears an encrypted result,
  which was sealed for the previous choice.

### Iteration 63 — key QR codes
- `KeyQRCode` (shared) makes a code from a `PublicKeyCard` with Core Image and reads one back
  from a `CIImage`, image data or a file; codes that are not ProEncrypter keys are skipped, so a
  photo with a menu or Wi-Fi code beside the key still works. Only public keys ever go into a
  code. Tested on the Mac by a round trip through a PNG.
- My Key shows its code on both platforms. Adding a contact: Mac "Read QR Code…" (an image
  file); iPhone "Scan QR Code" (VisionKit `DataScannerViewController`, offered only where the
  device supports it; camera usage text in English and Persian) and "QR Code from Photo".
- Review: the scanner stops at the first key and hands back the same text a paste would, so
  the fingerprint check and every `ContactsModel.add` rule apply unchanged.

### Iteration 64 — sender check (format v5)
- Encrypting for a person now also proves who sent it, as in HPKE's Auth mode: the file key is
  HKDF over two X25519 agreements, one-off key × recipient and sender's My Key × recipient.
  Only the sender (or the recipient) can compute the second, so a file that opens was made
  by the holder of that key. The recipient cannot prove it to anyone else (deniable), which
  suits private messages.
- The sender's public key is sealed in the header (AES-GCM under a key from the one-off
  agreement, 60 bytes), so only the recipient learns who sent the file. New version 5, so
  older apps say "unsupported" instead of "damaged"; v4 files still open, without a sender.
- `IdentityKey.sender(of:)` reads the sealed sender; the apps read it before decrypting (the
  original may be removed) but show it only once the file or message has opened. A test forges
  a file that names someone else as sender: the claim reads, the file does not open.
- App: a shared `MessageSender` and `SenderLabel` ("From Sara" in green; "From an unknown
  sender" plus the fingerprint in orange) on Mac and iPhone file rows and text results.
- Review / bug found: the Mac main window used Contacts through the environment but only the
  Settings scene was given it — the "Encrypt for" picker would have crashed at runtime. The
  window and the text sheet now get it explicitly. CI compiles views but does not render them;
  noted for the manual Mac check.

### Iteration 65 — renaming contacts, backing them up
- `ContactsModel.backupText()` writes a header line and one `pxkey1:… Name` line per contact:
  readable, diff-able, and every line also works pasted into Add Contact. `restore(fromBackup:)`
  goes through `add`, so every rule (own key, duplicates, broken keys) applies unchanged;
  keys already saved keep their current name, so an old backup never undoes a rename.
- Mac: a pencil button opens a rename alert; Back Up / Restore buttons with save/open panels.
  iPhone: Rename in the swipe actions and context menu; Back Up hands the file to the share
  sheet, Restore uses the file importer (security-scoped access opened for other apps' files).
- Review: a stray `@discardableResult` had drifted from `add` onto `name(of:)` in iteration 64;
  moved back.

### Iteration 66 — adding an unknown sender
- `MessageSender` keeps the sender's key line, so an unknown sender's label offers
  "Add to Contacts…": a name prompt that shows the fingerprint, then the usual
  `ContactsModel.add`. Labels already on screen are re-named at once
  (`refreshSenders` / `refreshSender`, via `MessageSender.renamed(using:)`).
- Review: the action reaches `SenderLabel` as an environment value set by one
  `addingSenders(to:onAdded:)` modifier at each root (Mac window, Mac text sheet, iPhone app),
  instead of threading the contacts model through every row. The Share extension sets none,
  so its rows show the label without the button — it has no Contacts screen.

### Iteration 67 — several people at once
- "Encrypt for" on files is now a menu of contacts to tick (`RecipientsMenu`); text keeps the
  single picker, since one block is for one person. `ProcessingSettings.recipients` carries
  `Recipient(name, card)`.
- With more than one person, `FileProcessingService.forEachRecipient` makes one copy (or one
  archive) per person in a "For <name>" folder next to the results, so copies never collide;
  progress is split evenly; the original is removed (if asked) only after the last copy.
  Each copy has its own one-off key, so one person's copy does not open for another (tested).
- `Recipient.folderName` makes a name safe as one folder: no slashes, colons or control
  characters, never hidden, at most 100 characters.
- Review: the fan-out lives in the service, behind the existing `process`/`encryptArchive`
  calls, so the view model, the row states and the batch summary did not change.

### Iteration 68 — one message for several people
- The text screen uses the same tick-menu as files. With several people the model makes one
  block per person (`blocksForPeople`); each is shown under "For <name>" with its own Copy
  (and Share on iPhone). They are not joined into one text: a disguised block must be pasted
  on its own, so one text with several blocks would not open.
- Changing the style re-writes every block from its container (no new encryption), and
  changing the people clears them, as for a single result.
- Review: `RecipientsMenu` now takes a `Binding<[Contact]>` and the toggle is an `Array`
  extension, so files and text share one control; the single-choice `RecipientPicker` and
  the view model's `toggleRecipient` are gone (file renamed to `RecipientsMenu.swift`).
