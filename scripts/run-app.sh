#!/usr/bin/env bash
# Builds build/ProEncrypter.app and opens it. Use this instead of `swift run ProEncrypter`
# to try everything that needs a real app bundle: translations (Persian), "Restart Now",
# Finder's Open With and Services menu, and the Dock icon.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
"$ROOT/scripts/build-app.sh"
open "$ROOT/build/ProEncrypter.app"
