# Releasing Pacer

Releases are prepared on the maintainer's Mac. Every git and GitHub step is run by hand.

## One-time setup: the update-signing key

Sparkle accepts an update only if the update is signed with the private key that matches `SUPublicEDKey` in `App/Info.plist`.

```sh
Tools/sparkle.sh generate_keys
```

This creates the private key in your login Keychain and prints the **public** key. The public key goes into `App/Info.plist › SUPublicEDKey`.

Back up the private key. If it's lost, installed copies can never be updated again:

```sh
Tools/sparkle.sh generate_keys -x ~/Desktop/pacer-update-private-key.txt
```

Store that file in a password manager, then delete it. **Never commit it.** `.gitignore` blocks common key file names, but don't rely on that.

## Each release

1. Raise the version in Xcode (target **ClaudePulse › General**):
   - **Version** (`MARKETING_VERSION`), e.g. 1.4.0 → 1.5.0
   - **Build** (`CURRENT_PROJECT_VERSION`): always higher than the last release's, or Sparkle won't offer the update
2. Write the release notes, one change per line, e.g. in `.build/notes.txt`.
3. Run:

   ```sh
   Tools/release.sh .build/notes.txt
   ```

   The script:
   - runs the tests
   - builds the signed Release app and re-signs Sparkle's helpers with the same certificate
   - checks the signature, team, entitlements, version and that no personal paths are in the app
   - makes `Pacer-x.y.z.dmg` and its SHA-256 file
   - signs the DMG for Sparkle and adds the release to `appcast.xml`, plus the copy in `docs/appcast.xml` that the app reads from GitHub Pages
   - updates the Homebrew cask `Casks/pacer.rb` with the new version and checksum
4. Run the git and GitHub commands the script prints, in that order. The DMG must be on GitHub before `appcast.xml` and `Casks/pacer.rb` are pushed.

This repository is also the Homebrew tap, so there is no second repository to update.

## Crash symbols (optional, once)

Release builds are stripped so they contain no personal paths. For Sentry to show function names instead of memory addresses, `Tools/release.sh` uploads the matching debug symbols (dSYMs) when `sentry-cli` is set up:

```sh
brew install getsentry/tools/sentry-cli
sentry-cli login
```

Then create `~/.sentryclirc` with your organisation and project slugs:

```ini
[defaults]
org = your-org-slug
project = pacer
```

The auth token from `sentry-cli login` stays in `~/.sentryclirc` on your Mac. It is never part of the repo.
