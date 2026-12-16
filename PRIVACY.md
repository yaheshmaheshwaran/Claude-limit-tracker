# Pacer privacy policy

Pacer runs entirely on your Mac. The developer runs no server and receives none of your data.

## What Pacer reads

- **Claude Code's sign-in token**, from the macOS Keychain item `Claude Code-credentials`, or from `~/.claude/.credentials.json`. Pacer reads it read-only, only to ask Anthropic for your usage. It is kept in memory and never written to disk, logged, copied or refreshed.
- **`~/.claude/settings.json`**, only if you install the optional status-line feed. Pacer backs the file up before changing it, and **Remove** restores your previous status line.

## What Pacer sends, and where

- **To `api.anthropic.com` only:** a request for your account usage, authorised with your sign-in token. This is the same request Claude Code's `/usage` command makes.
- **To GitHub, only if you allow update checks:** once a day Pacer downloads the small update feed (`appcast.xml`) from `raw.githubusercontent.com`, and the update itself from `github.com` when you choose to install one. Like any web request, this shows GitHub your IP address. No usage data or credentials are sent. Pacer asks before it starts checking, and you can turn it off in **Settings › General › Updates**.
- **Nothing else.** No analytics, no crash reports, no other third parties.

If optional, off-by-default diagnostics are added in a future version, this page will list exactly what they send before you can turn them on. They will never include your token or your usage numbers.

## What Pacer stores

Only on your Mac, in its own App Group container:
- usage history (percentages and reset times) and Pacer's settings
- a blurred copy of your wallpaper, used for the widgets' glass effect

**Settings › General › Clear…** deletes the usage history. Deleting the app and `~/Library/Group Containers/SYFN8ZQGV3.com.yahesh.claudepulse` removes everything.
