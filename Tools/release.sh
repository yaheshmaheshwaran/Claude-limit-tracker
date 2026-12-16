#!/bin/bash
# Prepares a Pacer release on this Mac:
#   runs the tests → builds the signed Release app → checks it → makes the DMG →
#   signs the DMG for Sparkle → adds the release to appcast.xml → updates the
#   Homebrew cask (Casks/pacer.rb).
# It never runs git and never talks to GitHub. At the end it prints the
# commands for you to run yourself.
#
# Usage: Tools/release.sh [notes.txt]
#   notes.txt (optional): one change per line, shown in the in-app update window.
set -euo pipefail
cd "$(dirname "$0")/.."

REPO_URL="https://github.com/yaheshmaheshwaran/Claude-limit-tracker"
TEAM="SYFN8ZQGV3"
OUT=".build/release"
DD="$OUT/DerivedData"
# One shared copy of the Swift packages (Sparkle, Sentry: several GB) for every
# build step and for Tools/sparkle.sh, so nothing is downloaded twice.
PKGS=".build/sparkle-tools/SourcePackages"
NOTES_FILE="${1:-}"

step() { printf '\n==> %s\n' "$1"; }
# xcodebuild -quiet still prints harmless debug-symbol (.pcm) and destination notes; hide them.
quiet() { "$@" 2>&1 | { grep -v -e '\.pcm' -e 'multiple matching destinations' -e '{ platform:macOS' || true; }; }
fail() { printf '\nRELEASE STOPPED: %s\n' "$1" >&2; exit 1; }

# ---------------------------------------------------------------- version
step "Reading the version"
settings=$(xcodebuild -project ClaudePulse.xcodeproj -scheme ClaudePulse -configuration Release -showBuildSettings \
  -derivedDataPath "$DD" -clonedSourcePackagesDirPath "$PKGS" 2>/dev/null)
setting() { awk -F' = ' -v k="$1" '$1 ~ "^ +"k"$" {print $2; exit}' <<<"$settings"; }
VERSION=$(setting MARKETING_VERSION)
BUILD=$(setting CURRENT_PROJECT_VERSION)
MIN_OS=$(setting MACOSX_DEPLOYMENT_TARGET)
[ -n "$VERSION" ] && [ -n "$BUILD" ] && [ -n "$MIN_OS" ] || fail "could not read the version from the project"
TAG="v$VERSION"
DMG_NAME="Pacer-$VERSION.dmg"
echo "Pacer $VERSION (build $BUILD), macOS $MIN_OS or later"

grep -q "<sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>" appcast.xml \
  && fail "$VERSION is already in appcast.xml. Raise MARKETING_VERSION and CURRENT_PROJECT_VERSION first."
LAST_BUILD=$(grep -o '<sparkle:version>[0-9]*</sparkle:version>' appcast.xml | grep -o '[0-9]\+' | sort -n | tail -1 || true)
if [ -n "$LAST_BUILD" ] && [ "$BUILD" -le "$LAST_BUILD" ]; then
  fail "build number $BUILD must be higher than the last release's ($LAST_BUILD), or Sparkle won't offer the update"
fi

PUBKEY=$(/usr/libexec/PlistBuddy -c "Print :SUPublicEDKey" App/Info.plist 2>/dev/null || true)
[ -n "$PUBKEY" ] || fail "SUPublicEDKey in App/Info.plist is empty. Run: Tools/sparkle.sh generate_keys"
[ -z "$NOTES_FILE" ] || [ -f "$NOTES_FILE" ] || fail "notes file not found: $NOTES_FILE"

FREE_MB=$(df -m . | awk 'NR==2 {print $4}')
[ "${FREE_MB:-0}" -ge 2048 ] || fail "only ${FREE_MB} MB free on this disk; free at least 2 GB first"

# ---------------------------------------------------------------- tests
step "Running the unit tests"
quiet xcodebuild test -project ClaudePulse.xcodeproj -scheme ClaudePulse -destination 'platform=macOS' \
  -derivedDataPath "$DD" -clonedSourcePackagesDirPath "$PKGS" -quiet || fail "unit tests failed"

# ---------------------------------------------------------------- build
step "Building the signed Release app"
rm -rf "$DD/Build/Products/Release"
quiet xcodebuild build -project ClaudePulse.xcodeproj -scheme ClaudePulse -configuration Release \
  -derivedDataPath "$DD" -clonedSourcePackagesDirPath "$PKGS" -quiet || fail "Release build failed"
APP="$DD/Build/Products/Release/Pacer.app"
[ -d "$APP" ] || fail "Pacer.app was not produced"

# ---------------------------------------------------------------- Sparkle helpers
# Sparkle ships its helpers ad-hoc signed. Sign them with the app's certificate
# (inside out), as Sparkle's documentation requires, then re-seal the app.
step "Signing Sparkle's helpers with your certificate"
IDENTITY=$(codesign -dvv "$APP" 2>&1 | awk -F= '/^Authority=/ && !found {print $2; found=1}')
[ -n "$IDENTITY" ] || fail "could not read the app's signing certificate"
FW="$APP/Contents/Frameworks/Sparkle.framework"
[ -d "$FW" ] || fail "Sparkle.framework is not embedded"
sign() { codesign --force --timestamp --options runtime --sign "$IDENTITY" "$@" 2>&1 | grep -v "replacing existing signature" || true; }
sign "$FW/Versions/B/XPCServices/Installer.xpc"
sign --preserve-metadata=entitlements "$FW/Versions/B/XPCServices/Downloader.xpc"
sign "$FW/Versions/B/Autoupdate"
sign "$FW/Versions/B/Updater.app"
sign "$FW"
sign --preserve-metadata=entitlements,requirements,flags "$APP"

# ---------------------------------------------------------------- checks
step "Checking the app"
codesign --verify --deep --strict "$APP" || fail "code signature does not verify"
while IFS= read -r code; do
  team=$(codesign -dv "$code" 2>&1 | awk -F= '/^TeamIdentifier=/{print $2}')
  [ "$team" = "$TEAM" ] || fail "${code#$APP/} is signed by team '$team', expected $TEAM"
done < <(find "$APP" \( -name "*.app" -o -name "*.appex" -o -name "*.xpc" -o -name "*.framework" -o -name Autoupdate \) -not -path "*/Versions/Current/*"; echo "$APP")
for code in "$APP" "$APP/Contents/PlugIns/ClaudePulseWidget.appex"; do
  entitlements=$(codesign -d --entitlements - --xml "$code" 2>/dev/null || true)
  [[ "$entitlements" == *get-task-allow* ]] && fail "debug entitlement (get-task-allow) found in $code"
done
[ "$(/usr/libexec/PlistBuddy -c 'Print :SUPublicEDKey' "$APP/Contents/Info.plist")" = "$PUBKEY" ] \
  || fail "the built app has a different update key than App/Info.plist"
[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")" = "$VERSION" ] \
  || fail "the built app has a different version"
grep -rqaF "$HOME" "$APP" && fail "the app contains your home folder path ($HOME)"
grep -rqaF "/Users/$(id -un)/" "$APP" && fail "the app contains your user folder path"
echo "Signature, team, entitlements, Sparkle, version and privacy checks passed."

# ---------------------------------------------------------------- crash symbols
# Release binaries are stripped (no personal paths), so Sentry needs the dSYMs to
# turn crash addresses into function names. Optional: skipped if sentry-cli isn't set up.
if [ -n "$(/usr/libexec/PlistBuddy -c 'Print :SentryDSN' App/Info.plist 2>/dev/null || true)" ]; then
  if command -v sentry-cli >/dev/null 2>&1 && sentry-cli info >/dev/null 2>&1; then
    step "Uploading debug symbols to Sentry"
    sentry-cli debug-files upload "$DD/Build/Products/Release" || fail "debug symbol upload failed"
  else
    echo
    echo "Note: sentry-cli isn't set up, so crash reports for $VERSION will show addresses"
    echo "instead of function names. See RELEASING.md › Crash symbols (optional)."
  fi
fi

# ---------------------------------------------------------------- DMG
step "Making $DMG_NAME"
STAGE="$OUT/dmg-stage"
DMG="$OUT/$DMG_NAME"
rm -rf "$STAGE" "$DMG" "$DMG.sha256"
mkdir -p "$STAGE"
ditto "$APP" "$STAGE/Pacer.app"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname "Pacer" -srcfolder "$STAGE" -format UDZO "$DMG" >/dev/null 2>"$OUT/hdiutil.log" \
  || { cat "$OUT/hdiutil.log" >&2; fail "could not create the DMG"; }
rm -rf "$STAGE"
(cd "$OUT" && shasum -a 256 "$DMG_NAME" > "$DMG_NAME.sha256")

# ---------------------------------------------------------------- Sparkle
step "Signing the DMG for in-app updates"
echo "(macOS may ask to let sign_update use the Sparkle key in your Keychain: click Allow.)"
SIGNATURE=$(Tools/sparkle.sh sign_update "$DMG") || fail "sign_update failed"
grep -q 'sparkle:edSignature=' <<<"$SIGNATURE" || fail "unexpected sign_update output: $SIGNATURE"

step "Adding $VERSION to appcast.xml"
PUBDATE=$(LC_ALL=C date -u "+%a, %d %b %Y %H:%M:%S +0000")
python3 -I - appcast.xml "$VERSION" "$BUILD" "$MIN_OS" "$PUBDATE" "$REPO_URL" "$TAG" "$DMG_NAME" "$SIGNATURE" "$NOTES_FILE" <<'PY'
import html, sys
path, version, build, min_os, pubdate, repo, tag, dmg, signature, notes_file = sys.argv[1:]
notes = []
if notes_file:
    with open(notes_file, encoding="utf-8") as f:
        notes = [l.strip().lstrip("-*• ").strip() for l in f if l.strip()]
body = "".join(f"<li>{html.escape(n)}</li>" for n in notes) or "<li>See the release notes on GitHub.</li>"
item = f"""<item>
      <title>Version {html.escape(version)}</title>
      <pubDate>{pubdate}</pubDate>
      <sparkle:version>{html.escape(build)}</sparkle:version>
      <sparkle:shortVersionString>{html.escape(version)}</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>{html.escape(min_os)}</sparkle:minimumSystemVersion>
      <sparkle:fullReleaseNotesLink>{repo}/releases/tag/{tag}</sparkle:fullReleaseNotesLink>
      <description><![CDATA[<ul>{body}</ul>]]></description>
      <enclosure url="{repo}/releases/download/{tag}/{dmg}" type="application/octet-stream" {signature.strip()}/>
    </item>"""
text = open(path, encoding="utf-8").read()
marker = "<!-- RELEASES -->"
if text.count(marker) != 1:
    sys.exit("appcast.xml must contain exactly one <!-- RELEASES --> marker")
# Newest release first: insert directly below the marker.
text = text.replace(marker, marker + "\n    " + item, 1)
open(path, "w", encoding="utf-8").write(text)
PY
xmllint --noout appcast.xml || fail "appcast.xml is not valid XML"
# Pacer 1.4.0 reads the feed from raw.githubusercontent.com (blocked by some internet
# providers); later versions read it from GitHub Pages. Publish the same feed in both places.
cp appcast.xml docs/appcast.xml

# ---------------------------------------------------------------- Homebrew
# This repo doubles as a Homebrew tap: Casks/pacer.rb always describes the latest DMG.
step "Updating the Homebrew cask"
SHA256=$(awk '{print $1}' "$DMG.sha256")
case "${MIN_OS%%.*}" in
  14) MACOS_SYMBOL=sonoma ;;
  15) MACOS_SYMBOL=sequoia ;;
  26) MACOS_SYMBOL=tahoe ;;
  *)  MACOS_SYMBOL="" ;;
esac
[ -n "$MACOS_SYMBOL" ] || fail "no Homebrew name for macOS $MIN_OS: add it to the case list in release.sh"
mkdir -p Casks
cat > Casks/pacer.rb <<EOF
cask "pacer" do
  version "$VERSION"
  sha256 "$SHA256"

  url "$REPO_URL/releases/download/v#{version}/Pacer-#{version}.dmg"
  name "Pacer"
  desc "Menu bar monitor for Claude Pro and Max usage limits"
  homepage "https://yaheshmaheshwaran.github.io/Claude-limit-tracker/"

  livecheck do
    url :url
    strategy :github_latest
  end

  auto_updates true
  depends_on macos: ">= :$MACOS_SYMBOL"

  app "Pacer.app"

  uninstall quit: "com.yahesh.claudepulse"

  zap trash: [
    "~/Library/Application Support/ClaudePulse",
    "~/Library/Caches/com.yahesh.claudepulse",
    "~/Library/Containers/com.yahesh.claudepulse.widget",
    "~/Library/Group Containers/$TEAM.com.yahesh.claudepulse",
    "~/Library/HTTPStorages/com.yahesh.claudepulse",
    "~/Library/Preferences/com.yahesh.claudepulse.plist",
  ]

  caveats <<~EOS
    Pacer is free and signed with a free Apple certificate, so it is not notarized.
    The first time you open it, macOS blocks it: open
      System Settings › Privacy & Security
    and click "Open Anyway". After that, Pacer updates itself.

    Pacer needs Claude Code installed and signed in once (run: claude).

    If you installed the status-line feed, remove it in Pacer › Settings › Data
    before uninstalling.
  EOS
end
EOF
ruby -c Casks/pacer.rb >/dev/null || fail "Casks/pacer.rb is not valid Ruby"

# ---------------------------------------------------------------- next steps
cat <<EOF

==> Done. Release files:
    $DMG
    $DMG.sha256
    appcast.xml and docs/appcast.xml now offer $VERSION to existing users.
    Casks/pacer.rb now installs $VERSION with Homebrew.

Now run these yourself, one at a time, in this order.
The DMG must be on GitHub before the feed that points to it.

  git add -A
  git commit -m "Release $VERSION"
  git tag $TAG
  git push origin $TAG

Then create the GitHub release (either way):
  • Website: $REPO_URL/releases/new › choose tag $TAG › title "Pacer $VERSION"
    › attach $DMG_NAME and $DMG_NAME.sha256 from $OUT › Publish release
  • Or:  gh release create $TAG "$DMG" "$DMG.sha256" --title "Pacer $VERSION" --verify-tag --generate-notes

Last, publish the feed and the Homebrew cask so users see the update:

  git push
EOF
