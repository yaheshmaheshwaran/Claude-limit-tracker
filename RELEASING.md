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
   - signs the DMG for Sparkle and adds the release to `appcast.xml`
4. Run the git and GitHub commands the script prints, in that order. The DMG must be on GitHub before `appcast.xml` is pushed.
