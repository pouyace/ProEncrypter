# Security notes

ProEncrypter is meant to keep the *contents* of your files private from anyone who gets hold
of the encrypted `.pxenc` files — a lost laptop backup, a shared cloud folder, an email
attachment. This page states plainly what it protects, what it cannot, and why.

## What is protected

| Item | How |
|------|-----|
| File contents | AES-256-GCM per 1 MiB record; any change, reorder, truncation or extension is detected |
| Original file name and size | Stored only inside the encrypted metadata record |
| Archives | The list of files and their names is inside the encrypted stream |
| The password | Never stored, unless you turn on Keychain storage; only a PBKDF2-SHA256 key is derived from it |
| Brute force | PBKDF2 with 600 000 / 1.5 M / 4 M iterations (Standard / High / Maximum) and a random 16-byte salt per file |
| Encrypt for a person | X25519: a new one-off key per file is combined with the contact's public key, and HKDF-SHA256 with the file's salt makes the AES-256 key. Only the matching private key (My Key, in the Keychain) opens it; no password is involved. Compare the fingerprint when adding a contact |
| Who sent it | Since format v5 the sender's own key is part of the agreement too (as in HPKE Auth mode), so a file that opens shows "From <contact>" truthfully; a key not in Contacts shows as an unknown sender with its fingerprint. The sender's key is sealed in the header, so only the recipient sees it. The proof convinces only the recipient: they could have made the file themselves, so it cannot be shown to others as evidence |
| Keyfile (optional) | A second secret: the PBKDF2 key is combined with the keyfile's SHA-256 via HKDF, so a guessed password alone opens nothing. Lose the keyfile and the file is lost too — keep a backup. Adding or removing it re-encrypts the file with a fresh salt, so the old copy's key is useless for the new one |

## What is visible without the password

- That a file is a ProEncrypter file (the `PXENC` header), its format version and security level, whether it needs a keyfile (not which one), and for files sent to a person, the one-off public key (not who it is for or who sent it).
- **Its approximate size.** The encrypted file is the original plus a few dozen bytes per MiB.
  With *Hide exact file sizes* on, content is padded with encrypted zeros to a Padmé size step
  (at least 1 KB, at most 12% extra), so only a coarse size range is visible; the exact size
  is then stored only inside the encrypted metadata.
  That metadata is itself padded to a 128-byte step, so its length gives away neither the
  digits of the size nor the length of the original name (names over ~70 characters aside).
- **Text messages:** always padded, so every message up to 256 bytes gives a block of one
  length; longer ones show a coarse size range, like files. A *disguised* block (Words, Emoji,
  Persian Letters) is the same encrypted container written with other symbols: it hides *that*
  a message is encrypted from a casual look, not its content any better. Anyone with
  ProEncrypter, or its open source code, can tell a disguised block is one — only the password
  (and keyfile) protect what it says. Its clear header (version, security level) is still
  inside, just not readable at a glance.
- File-system metadata: creation and modification dates, the folder it sits in, and — unless
  "Hide file names" is on — the original name in the `.pxenc` file name.

## Limits worth knowing

- **Weak passwords can be guessed.** The key derivation only makes each guess slower. Use the
  generator or a long passphrase. There is no recovery if the password is lost.
- **"Move originals to Trash" is not secure deletion.** It runs only after the encrypted copy
  verifies, but the original's blocks may survive on disk, in APFS snapshots, Time Machine or
  cloud sync. On modern SSDs only full-disk encryption (FileVault) really protects deleted data.
- **Passwords in memory.** Swift `String`s are immutable and may be copied by the system
  (text fields, undo, accessibility), so they cannot be reliably wiped. ProEncrypter wipes the
  byte buffers it owns — the UTF-8 copy used for key derivation and the derived key — with
  `memset_s`; CryptoKit zeroes its own key storage. To shorten the window, the password fields
  are cleared after a few idle minutes (configurable) and whenever the Mac sleeps or locks.
- **Keychain storage (optional, off by default)** trades convenience for exposure: anyone who
  can use your unlocked Mac account can open those files. Entries never sync to other devices.
- **Previews** are decrypted into memory only; like any memory, it can be paged to the (encrypted)
  macOS swap file.
- **No plaintext temporary files.** Encryption and re-encryption stream between files; partial
  outputs are written under a temporary name and removed on failure.

## Reporting a problem

Please open a private security advisory on the repository rather than a public issue.
