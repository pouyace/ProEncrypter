# ProEncrypter

A clean, native macOS app that locks any file — photos, movies, text, anything — behind a
password. Encrypted files get the `.pxenc` extension and cannot be opened by any other app
(their name and type are hidden too). Drop them back into ProEncrypter with the right
password to get the original back.

## Features

- Drag & drop or browse for any number of files — or whole folders (recursive)
- Optionally combine many files into **one** encrypted archive (streamed, never staged unencrypted); folders keep their subfolders
- Automatic detection: plain files are encrypted, `.pxenc` files are decrypted
- Finder integration: `.pxenc` files get a lock icon and open in ProEncrypter; drop anything on the Dock icon
- AES-256-GCM authenticated encryption, PBKDF2-SHA256 (600k iterations) key derivation
- Streams in 1 MiB chunks — multi-gigabyte movies use almost no memory
- Original file name is stored *inside* the encrypted payload; optional random output names
- Tamper / truncation detection; wrong passwords are reported clearly
- Never overwrites: output gets a unique name; failed runs leave no partial files
- Password strength meter, confirmation field, Caps Lock warning and one-click strong password generator
- Settings window (⌘,) with three security levels (PBKDF2 600k / 1.5M / 4M iterations)
- Per-file progress, cancel at any time, reveal results in Finder
- Preview encrypted photos, PDFs, audio, videos and text right in the app — decrypted in memory only, never saved
- Save just the file you are previewing — a single file or one file from an archive — with "Save As…" (⇧⌘S), or drag its icon into Finder or Mail; the decrypted copy is written straight to where you drop it
- Open a previewed file in the app that usually opens it (⇧⌘O) — through a private temporary copy that is deleted when the Mac locks or ProEncrypter quits
- Copy a previewed text with one click; the clipboard is concealed from clipboard managers and cleared after a minute
- Preview an encrypted archive as its file list, open any file in it from memory (double-click), and restore only the files or folders you pick ("Decrypt Selected…")
- Optional keyfile as a second factor: choose any file or create a random one; files then need both.
  It also applies to text blocks and upgrades; Change Password can add a keyfile to existing files or remove it
- Optional: remember where the keyfile is (only its location, which follows the file if you move it)
- Optional: hide the exact file size — encrypted files are padded to a size step (≤ 12% larger)
- Optional: save each file's password in your Keychain and open it later without typing (off by default)
- The typed password is cleared after a few idle minutes and whenever the Mac sleeps or locks
- Drag finished files straight out of the list into Finder or Mail
- Right-click → Services in Finder (files) or in any app (selected text) to hand them to ProEncrypter
- Encrypt a message as a text block to paste into any chat or email, and decrypt pasted blocks (⌘T).
  Choose how the block looks: marked BEGIN…END, or disguised as ordinary English words, a row of
  emoji, or Persian letters (switching style after encrypting re-writes the same result).
  All styles are the same AES-256 encryption — a disguise only makes
  the message not *look* encrypted — and any of them is recognised when pasted on its own
- My Key and Contacts (Settings): your own public key to give to people, and the keys people give
  you, each with a fingerprint to compare so a swapped key is noticed. Contacts can be renamed and backed up to a text file. Keys can also be exchanged as QR codes
  (scan with the iPhone camera, or read from a photo or screenshot). Choose a contact under
  *Encrypt for* (one or several) to seal files or text messages only they can open, with no password; files sent to you open
  with your key and say who sent them ("From Sara", or an unknown sender with the key's fingerprint)
- Copy as Text Block: an encrypted file up to 1 MB (right-click it) becomes a pasteable block; the
  recipient pastes it into the text window and chooses Save as File to get the same `.pxenc` back
- Verify an encrypted file: checks the password and that every byte is authentic, without decrypting to disk
- Change the password of an encrypted file in place — re-encrypted stream to stream, never decrypted to disk
- Keyboard-first: ⌘O add files, ⌘↩ start, ⌘. cancel, ⌘K clear finished, ⌘Y preview the selected file, ⌘T encrypt text
- Each encrypted file shows the security level it was locked with — read without the password;
  older, weaker files are flagged and can be upgraded in place — one by one or all at once —
  while keeping their password; a notification reports how the upgrade went
- Finder-like list: ↑/↓ to select, ⌘-click for several, Space to preview, ⌫ to remove
- Change the password of several selected files at once
- VoiceOver-friendly rows and actions; honours Reduce Motion
- A sound when long runs finish, and a notification if you switched to another app
- Choose an output folder or save next to the original — remembered between launches
- Optional "Move originals to Trash", only after the encrypted copy is verified with your password
- Copied passwords and decrypted text are hidden from clipboard managers and cleared after a minute
- Search decrypted text in the preview with ⌘F
- Files opened in another app from a preview are private copies, deleted when the app quits —
  or, with a setting, as soon as the preview closes
- `pxenc`, a command-line tool for scripts and the Terminal (see below)
- English and فارسی (Persian, right-to-left, with Persian digits in sizes and counts) — follows the system language or pick one in Settings

## Requirements

- macOS 13 Ventura or later
- Xcode 15+ / Swift 5.9+

## iPhone

The iPhone (and iPad) app in `iOS/` opens and creates the same `.pxenc` files. It shares the
engine and the view models with the Mac app; only its screens are new. Pick files or photos,
encrypt or decrypt them (with an optional keyfile), preview them from memory, share the results
or find them in the Files app, and encrypt text blocks (small encrypted files too: long press,
Copy as Text Block). Tapping a `.pxenc` file in Files opens it
in the app, and "ProEncrypter" in any app's share sheet encrypts photos, videos and files on
the spot. Saved passwords are only used after Face ID, the iPad shows the files and the
password side by side, and the app speaks English and Persian (choose in iOS Settings ›
ProEncrypter › Language). Swipe an encrypted file to verify it or change its password; the app reopens on the tab you
last used. Touch
and hold the Home Screen icon for Encrypt Photos or Encrypt Text. To run it, on a Mac with Xcode:

```bash
brew install xcodegen
```

```bash
cd iOS && xcodegen generate && open ProEncrypter.xcodeproj
```

Details, and what comes next, are in [docs/iOS.md](docs/iOS.md).

## Build & run

Build the app bundle into `build/ProEncrypter.app` and open it:

```bash
scripts/run-app.sh
```

Or only build it (to copy into /Applications, for example):

```bash
scripts/build-app.sh
```

`swift run ProEncrypter` also starts the app and is quicker while coding, but it runs a bare
binary without the app bundle. It is always in English (the translations live in the bundle),
and "Restart Now", Open With and the Services menu need the bundle too.

Translations live in `Resources/Localization/<lang>.lproj/Localizable.strings` (keys are the
English text) and are copied into the app bundle by `build-app.sh`.

Regenerate the icons after editing `Resources/Icons/*.svg` (needs Node + Playwright):

```bash
node scripts/render-icons.js
```

Run the tests (engine + view model):

```bash
swift test
```

You can also open `Package.swift` in Xcode and press ⌘R.

## Command line

The app bundle contains `pxenc`, which uses the same engine and file format:

```bash
sudo ln -s /Applications/ProEncrypter.app/Contents/Helpers/pxenc /usr/local/bin/pxenc
```

```bash
pxenc encrypt holiday.jpg notes.txt --hide-size --level high
```

```bash
pxenc encrypt ~/Pictures/Trip --archive Trip
```

```bash
pxenc info holiday.jpg.pxenc
```

For scripts, `--json` prints one array with an object per file (`format`, `securityLevel`,
`iterations`, `requiresKeyfile`, `padded`; `null` where the header does not say):

```bash
pxenc info --json *.pxenc
```

`list --json` does the same for archives: each object has the `file` and its `entries`, each
with a `path` and a `byteCount`. `encrypt --json` and `decrypt --json` report what was written:
each object has the `inputs` (absolute paths, every root of an archive, or `-` for piped data)
and the `output` path. `verify --json` gives each intact file's `file`, `originalName` and
`byteCount`. Failed files go to standard error, and the array is printed even when empty.

```bash
pxenc encrypt --json --password-stdin *.jpg < password.txt
```

```bash
pxenc list Trip.pxbundle.pxenc
```

`armor` prints a small `.pxenc` file (up to 1 MB) as a text block, in any style; `unarmor`
saves blocks from text files, or piped in, as `.pxenc` files again. Neither needs the password.

```bash
pxenc armor --style emoji photo.jpg.pxenc | pbcopy
```

```bash
pbpaste | pxenc unarmor - -o ~/Downloads
```

```bash
pxenc decrypt Trip.pxbundle.pxenc --only "Day 1" --only route.txt
```

```bash
printf '%s\n' "$PASSWORD" | pxenc decrypt holiday.jpg.pxenc -o ~/Desktop --password-stdin
```

```bash
pxenc decrypt Trip.pxbundle.pxenc --stdout --only route.txt | less
```

```bash
pg_dump mydb | pxenc encrypt - --name mydb.sql -o ~/Backups
```

```bash
ssh backup-host cat mydb.sql.pxenc | pxenc decrypt - --stdout | psql mydb
```

Passwords are asked at the terminal without echo (twice when encrypting); `--keyfile` adds a
keyfile. Folders go into one archive with `--archive`, which decrypts back into a folder with its
subfolders. `--stdout` sends one decrypted file (for an archive, the one named with `--only`)
to a pipe; each chunk is checked before it is written, and a damaged file still ends with exit
status 1. `encrypt -` encrypts what is piped in under the name given with `--name` (the data
is held in memory, and the password is asked at the terminal). `decrypt -`, `verify -`,
`list -` and `info -` read an encrypted file from a pipe as it arrives; `decrypt` writes it into the working
folder, `--output` or `--stdout`. For tab completion in zsh, add `eval "$(pxenc completion zsh)"` to `~/.zshrc`. In a
terminal, a progress line shows how far each file is. `pxenc --help` lists every option. It exits with 1 if any file failed and 2 for a usage
error. Or run it from the checkout with `swift run pxenc --help`.

## Architecture

```
Sources/
├── EncryptionCore/          # UI-free engine (library, fully unit-tested)
│   ├── Crypto/              # KeyDerivation (PBKDF2), RecordCipher (AES-GCM)
│   ├── Format/              # EncryptedFileHeader, FileMetadata, RecordIO framing
│   ├── Services/            # FileEncryptor, FileDecryptor, inspector, password strength
│   └── Support/             # Errors, binary coding, secure random
├── PXEncCLI/                # Command-line parsing and runner (tested without a process)
├── pxenc/                   # main.swift for the `pxenc` tool
└── ProEncrypterApp/         # SwiftUI app, MVVM
    ├── Shared/              # Platform-neutral, also compiled into the iPhone app:
    │   ├── Models/          #   FileItem, FilePreview, BatchSummary, …
    │   ├── Services/        #   FileProcessing, preview, Keychain, preferences → bridge to the engine
    │   └── ViewModels/      #   EncryptionViewModel, PreviewModel, … (@MainActor)
    ├── App/                 # @main entry point, menus, Finder Services (Mac)
    ├── Services/            # Mac-only: clipboard, notifications, lock/idle monitor, drag promises
    └── Views/               # ContentView, DropZone, FileList, PasswordPanel, ActionBar, Theme
iOS/
├── project.yml              # XcodeGen spec: iPhone app = Shared/ + these screens + EncryptionCore
├── ProEncrypter/            # iPhone composition root, screens, share sheet
├── ShareExtension/          # "ProEncrypter" in other apps' share sheets
└── Common/                  # Views both use: file row, password fields, haptics
```

- **Dependency rule:** the app and `pxenc` depend on `EncryptionCore`; the core knows nothing about UI.
- **Protocols at the seams:** `KeyDeriving` and `FileProcessing` allow substitution in tests.
- **Concurrency:** heavy work runs in detached tasks; cancellation is forwarded and checked per chunk.

## File format (`.pxenc`, versions 1–3)

| Part | Contents |
|------|----------|
| Header (35 bytes, clear) | `PXENC` magic, version, KDF id, iterations, 16-byte salt, 4-byte nonce prefix, chunk size |
| Record 0 | encrypted JSON metadata (original file name and size) |
| Records 1…n | encrypted file chunks; the last one is marked *final* |

Version 2 is identical except that the chunks end with zero padding (Padmé size steps) and the
metadata records how many padding bytes follow the content. Version 3 marks files that need a
keyfile besides the password (KDF id 2: PBKDF2 of the password, then HKDF-SHA256 with the
keyfile's SHA-256 as salt); its padding is optional and recorded in the metadata. Files without
padding or keyfile are still written as version 1, so older builds keep opening them.

Archives use the same container; the plaintext is a small bundle stream
(`PXBNDL`, entry count, then name/size/bytes per file) and the inner name ends in `.pxbundle`.

Each record is `kind (1) | length (4) | AES-GCM ciphertext + 16-byte tag`. The nonce is
`prefix ‖ record index`, and the authenticated data is `header ‖ kind ‖ index`, so records
cannot be swapped, re-labelled, dropped or appended without detection.

> ⚠️ There is no password recovery. If you forget the password, the data is gone.

See [SECURITY.md](SECURITY.md) for what is and is not protected (file size, metadata, deleted
originals, passwords in memory).
