# Pacer

[![Tests](https://github.com/yaheshmaheshwaran/Claude-limit-tracker/actions/workflows/tests.yml/badge.svg)](../../actions/workflows/tests.yml)

**See your Claude Pro/Max usage limits at a glance: menu bar, dashboard and desktop widgets for macOS.**

**[Website](https://yaheshmaheshwaran.github.io/Claude-limit-tracker/)** · **[Download](../../releases/latest)** · **[Project status](https://yaheshmaheshwaran.github.io/Claude-limit-tracker/status/)**

Pacer shows your 5-hour session and weekly limits, when they reset, how fast you're using them, and whether you're on pace to run out before the reset.

> Pacer is an independent, unofficial app. It is not affiliated with, endorsed by, or supported by Anthropic. "Claude" is a trademark of Anthropic.

## Features

- **Menu bar rings** for the 5-hour session and weekly limits
- **Dashboard** with history charts, speed, pace and projected time to limit
- **Desktop widgets** (small, medium, large) with a refresh button
- **Notifications** when usage crosses your thresholds, when you are on pace to run out, and shortly before a limit resets
- **Recommendations** based on your actual pace
- **In-app updates** with Sparkle. Every update is verified against the developer's signing key before it installs
- **Private by design:** everything runs on your Mac. No account, no server, no tracking. Anonymous crash reports are opt-in

## Requirements

- macOS 14 Sonoma or later
- A Claude **Pro or Max** plan
- [Claude Code](https://docs.anthropic.com/en/docs/claude-code) installed and signed in once (`claude` in Terminal). Pacer reuses its sign-in.

## Install

1. Download `Pacer-x.y.z.dmg` from the [latest release](../../releases/latest).
2. Open the DMG and drag **Pacer** into **Applications**.
3. Open Pacer. macOS will say it can't verify the developer. This is expected (see [why](#why-does-macos-warn-me)). Click **Done**.
4. Open **System Settings › Privacy & Security**, scroll down, and click **Open Anyway** next to "Pacer was blocked". Confirm with your password.
5. When macOS asks whether Pacer may use the "Claude Code-credentials" Keychain item, click **Always Allow**.
6. Optional: right-click the desktop › **Edit Widgets** › search for **Pacer**.

You only do steps 3–5 once. Updates install from inside the app.

### Or with Homebrew

```sh
brew tap yaheshmaheshwaran/pacer https://github.com/yaheshmaheshwaran/Claude-limit-tracker
```
```sh
brew install --cask yaheshmaheshwaran/pacer/pacer
```

Then do steps 3–5 above once. Pacer updates itself after that.

### Why does macOS warn me?

Pacer is free, and is signed with a free Apple developer certificate. Apple's notarization requires a paid developer membership, so macOS asks you to confirm the first launch. The app's source code is all here. You can read it or [build it yourself](#build-from-source).

## How it works

1. **Sign-in:** Claude Code stores its sign-in token in your macOS Keychain (or in `~/.claude/.credentials.json`). Pacer reads it **read-only**, keeps it **in memory only**, and never stores, logs or refreshes it.
2. **Usage:** every 5 minutes (configurable from 2 to 30), Pacer asks `api.anthropic.com` for your account usage. This is the same data Claude Code's `/usage` command shows: the 5-hour and weekly utilisation and their reset times. Pacer backs off automatically on errors and honours rate limits.
3. **Optional status-line feed:** in **Settings › Data** you can let Claude Code's documented status line pass its `rate_limits` to Pacer as a second source. Pacer backs up `~/.claude/settings.json` first and keeps your existing status line working. **Remove** restores it.
4. **On your Mac:** history, speed, pace, projections and recommendations are calculated locally. The widgets read the same data from a folder they share with the app.

| Metric | Source |
|---|---|
| 5-hour and weekly %, reset times | **Anthropic's servers** |
| Speed, pace, projections | Calculated by Pacer from its own observations |
| Today's activity | **Estimate**: Claude has no daily limit. This is the sum of weekly-% increases Pacer saw today |

> The usage endpoint is undocumented and may change. If it does, Pacer tells you so instead of showing wrong numbers. Check for an update.

## Privacy

Pacer has no servers. Your sign-in token is sent only to `api.anthropic.com`. Crash reports are off unless you allow them. See [PRIVACY.md](PRIVACY.md).

## Project status

Live download counts per version, the latest release and the test status: **[status page](https://yaheshmaheshwaran.github.io/Claude-limit-tracker/status/)**.

## Troubleshooting

| Problem | Fix |
|---|---|
| "Claude Code sign-in not found" | Install Claude Code and run `claude` once to sign in |
| "Sign-in has expired" / 401 | Run `claude` once. Claude Code refreshes its own sign-in |
| "Keychain access was denied" | Click **Refresh** and choose **Always Allow** |
| Widgets are empty | Open Pacer once, then remove and re-add the widget |

## Build from source

Needs Xcode 16 or later.

```sh
xcodebuild -project ClaudePulse.xcodeproj -scheme ClaudePulse -configuration Release -derivedDataPath DerivedData build
```

Run the unit tests (parsing, analytics, recommendations, formatting). They never launch the app or touch your Keychain:

```sh
xcodebuild test -project ClaudePulse.xcodeproj -scheme ClaudePulse -destination 'platform=macOS'
```

Signing settings are in `Config/Signing.xcconfig`. To sign with your own team, set `DEVELOPMENT_TEAM` and `APP_GROUP_ID = <TEAMID>.com.yahesh.claudepulse`.

**Layout**

- `Shared/`: models, history store, analytics, recommendation engine, rings and charts (app and widget)
- `App/Services/`: Keychain credentials, endpoint client, status-line bridge, settings, notifications
- `App/Views/`: dashboard, menu bar popover, settings
- `Widget/`: small, medium and large widgets
- `Tests/PacerTests/`: unit tests
- `docs/`: the website and status page (GitHub Pages)
- `Casks/`: the Homebrew cask, updated by `Tools/release.sh`

## License

[MIT](LICENSE)
