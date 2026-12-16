#!/bin/bash
# Runs one of Sparkle's command-line tools from the Sparkle package this project uses.
#   Tools/sparkle.sh generate_keys            create the update-signing key (once), print the public key
#   Tools/sparkle.sh generate_keys -x FILE    export the private key to FILE as a backup
#   Tools/sparkle.sh sign_update FILE.dmg     sign an update (used by Tools/release.sh)
set -euo pipefail
cd "$(dirname "$0")/.."
[ $# -ge 1 ] || { sed -n '2,5p' "$0"; exit 1; }

DD=".build/sparkle-tools"
find_bin() { find "$DD/SourcePackages/artifacts" -type d -path "*/Sparkle/bin" 2>/dev/null | head -1; }
BIN=$(find_bin)
if [ -z "$BIN" ]; then
  echo "Fetching the Sparkle package (one time)…" >&2
  xcodebuild -resolvePackageDependencies -project ClaudePulse.xcodeproj -scheme ClaudePulse -derivedDataPath "$DD" >/dev/null
  BIN=$(find_bin)
fi
[ -x "$BIN/$1" ] || { echo "Unknown Sparkle tool: $1 (available: $(ls "$BIN" | tr '\n' ' '))" >&2; exit 1; }
tool="$1"; shift
exec "$BIN/$tool" "$@"
