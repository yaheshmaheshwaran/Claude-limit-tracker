# Pacer privacy policy

Pacer runs entirely on your Mac. The developer runs no server. The only data the developer can ever see is anonymous crash reports, and only if you turn them on.

## What Pacer reads

- **Claude Code's sign-in token**, from the macOS Keychain item `Claude Code-credentials`, or from `~/.claude/.credentials.json`. Pacer reads it read-only, only to ask Anthropic for your usage. It is kept in memory and never written to disk, logged, copied or refreshed.
- **`~/.claude/settings.json`**, only if you install the optional status-line feed. Pacer backs the file up before changing it, and **Remove** restores your previous status line.

## What Pacer sends, and where

- **To `api.anthropic.com`:** a request for your account usage, authorised with your sign-in token. This is the same request Claude Code's `/usage` command makes.
- **To GitHub, only if you allow update checks:** once a day Pacer downloads the small update feed (`appcast.xml`) from Pacer's GitHub Pages site (`yaheshmaheshwaran.github.io`; version 1.4.0 uses `raw.githubusercontent.com`), and the update itself from `github.com` when you choose to install one. Like any web request, this shows GitHub your IP address. No usage data or credentials are sent. Pacer asks before it starts checking, and you can turn it off in **Settings › General › Updates**.
- **To Sentry, only if you allow crash reports:** see below.
- **Nothing else.** No analytics, no advertising, no other third parties.

## Crash reports (off until you allow them)

Pacer asks once, in the menu bar popover. You can change your answer at any time in **Settings › Privacy**. If you allow it, Pacer uses [Sentry](https://sentry.io) to send:

- **when Pacer crashes:** the stack trace (which code was running), Pacer's version, the macOS version and the Mac model
- **each time Pacer runs:** a session record (version, start, crashed or not) with a random install ID. This shows how many people use each version and how often it crashes.

Before anything leaves your Mac, Pacer removes:
- your computer's name and any user details
- your home-folder path, which contains your macOS user name
- anything that looks like a sign-in token

Pacer never puts your Claude sign-in, your usage numbers or your settings into a report. It collects no network activity, screenshots or performance traces. The Sentry project is set not to store IP addresses. Sentry stores reports in the United States. Reports waiting to be sent are kept in `~/Library/Caches/com.yahesh.claudepulse`.

## What Pacer stores

Only on your Mac, in its own App Group container:
- usage history (percentages and reset times) and Pacer's settings
- a blurred copy of your wallpaper, used for the widgets' glass effect

**Settings › General › Clear…** deletes the usage history. Deleting the app and `~/Library/Group Containers/SYFN8ZQGV3.com.yahesh.claudepulse` removes everything.
