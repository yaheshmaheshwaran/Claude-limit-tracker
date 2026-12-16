<a href="https://yaheshmaheshwaran.github.io/Claude-limit-tracker/">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/readme-dark.png">
    <img src="docs/assets/readme-light.png" alt="Pacer: know how much Claude you have left. A Mac menu bar app showing your Claude session and weekly limits.">
  </picture>
</a>

<p align="center">
  <a href="../../releases/latest"><img src="https://img.shields.io/badge/Download_for_Mac-free-D97757?style=for-the-badge&logo=apple&logoColor=white" alt="Download for Mac"></a>
</p>

<p align="center">
  <a href="../../releases/latest"><img src="https://img.shields.io/github/v/release/yaheshmaheshwaran/Claude-limit-tracker?label=version&color=D97757" alt="Latest version"></a>
  <a href="https://yaheshmaheshwaran.github.io/Claude-limit-tracker/status/"><img src="https://img.shields.io/github/downloads/yaheshmaheshwaran/Claude-limit-tracker/total?color=C6A77C" alt="Downloads"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-6E6259" alt="macOS 14 or later">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-all_rights_reserved-6E6259" alt="License: all rights reserved"></a>
  <a href="../../actions/workflows/tests.yml"><img src="https://github.com/yaheshmaheshwaran/Claude-limit-tracker/actions/workflows/tests.yml/badge.svg" alt="Tests"></a>
</p>

<p align="center">
  <a href="https://yaheshmaheshwaran.github.io/Claude-limit-tracker/"><b>Website</b></a> ·
  <a href="#-get-started"><b>Install</b></a> ·
  <a href="#%EF%B8%8F-how-it-works"><b>How it works</b></a> ·
  <a href="https://yaheshmaheshwaran.github.io/Claude-limit-tracker/status/"><b>Project status</b></a> ·
  <a href="PRIVACY.md"><b>Privacy</b></a>
</p>

---

**Pacer** shows your Claude **Pro** and **Max** usage limits right in your Mac's menu bar: the 5-hour session, the weekly limit, when each one resets, how fast you're using them, and whether you're on pace to run out before the reset.

> [!NOTE]
> Pacer is an independent, unofficial app. It is not affiliated with, endorsed by, or supported by Anthropic. "Claude" is a trademark of Anthropic.

## ✨ Features

| 🟠 **Menu bar rings** | 📊 **Dashboard** | 🧩 **Desktop widgets** |
| :-- | :-- | :-- |
| Session and weekly limits, always visible, with the time to each reset | History charts, speed, pace and projected time to limit | Small, medium and large, with a refresh button |
| 🔔 **Notifications** | 💡 **Recommendations** | 🔒 **Private by design** |
| When you cross your thresholds, when you're on pace to run out, and just before a reset | Advice based on how you actually work | Everything runs on your Mac. No account, no server, no tracking |

New versions install from inside the app, and every update is checked against the developer's signing key before it installs.

## 🚀 Get started

**You need:** macOS 14 Sonoma or later, a Claude **Pro or Max** plan, and [Claude Code](https://docs.anthropic.com/en/docs/claude-code) signed in once (run `claude` in Terminal). Pacer reuses that sign-in.

1. **Download** `Pacer-x.y.z.dmg` from the [latest release](../../releases/latest), open it, and drag **Pacer** into **Applications**.
2. **Open Pacer.** macOS says it can't verify the developer. That's expected ([why?](#why-does-macos-warn-me)). Click **Done**.
3. **Allow it once:** open **System Settings › Privacy & Security**, scroll down, and click **Open Anyway** next to "Pacer was blocked". Confirm with your password.
4. **Allow the sign-in:** when macOS asks about the "Claude Code-credentials" Keychain item, click **Always Allow**.

That's it. Pacer appears in your menu bar. To add a widget, right-click the desktop › **Edit Widgets** › search for **Pacer**.

> [!TIP]
> You only do steps 2–4 once. After that, Pacer updates itself from inside the app.

<details>
<summary><b>🍺 Install with Homebrew instead</b></summary>
<br>

```sh
brew tap yaheshmaheshwaran/pacer https://github.com/yaheshmaheshwaran/Claude-limit-tracker
brew install --cask yaheshmaheshwaran/pacer/pacer
```

Then do steps 2–4 above once.
</details>

<details>
<summary><b id="why-does-macos-warn-me">🤔 Why does macOS warn me?</b></summary>
<br>

Pacer is free and signed with a free Apple developer certificate. Apple's notarization needs a paid developer membership, so macOS asks you to confirm the first launch. All of Pacer's source code is here, so you can read it, or [build it yourself](#%EF%B8%8F-build-from-source) to check it.
</details>

## ⚙️ How it works

```mermaid
flowchart LR
    K["🔑 Claude Code sign-in<br/>your Keychain, read-only"] --> P(("Pacer"))
    P <--> A["☁️ api.anthropic.com<br/>your usage"]
    P --> M["Menu bar"]
    P --> D["Dashboard"]
    P --> W["Widgets"]
    P --> N["Notifications"]
    style P fill:#D97757,stroke:#A9502E,color:#fff
```

1. **Sign-in.** Claude Code keeps its sign-in token in your macOS Keychain (or in `~/.claude/.credentials.json`). Pacer reads it **read-only**, keeps it **in memory only**, and never stores, logs or refreshes it.
2. **Usage.** Every 5 minutes (you can choose 2 to 30), Pacer asks `api.anthropic.com` for your usage. This is the same data Claude Code's `/usage` command shows. Pacer backs off on errors and respects rate limits.
3. **On your Mac.** History, speed, pace, projections and recommendations are all calculated locally. The widgets read the same data.

| What you see | Where it comes from |
| :-- | :-- |
| 5-hour and weekly %, reset times | **Anthropic's servers** |
| Speed, pace, projections | Calculated by Pacer from its own history |
| Today's activity | **An estimate.** Claude has no daily limit, so this adds up the weekly-% increases Pacer saw today |

<details>
<summary><b>Optional: a second data source from Claude Code's status line</b></summary>
<br>

In **Settings › Data** you can let Claude Code's documented status line pass its `rate_limits` to Pacer. Pacer backs up `~/.claude/settings.json` first and keeps your existing status line working. **Remove** restores it.
</details>

> [!IMPORTANT]
> The usage endpoint isn't officially documented and may change. If it does, Pacer tells you so instead of showing wrong numbers, and an update fixes it.

## 🔒 Privacy

Pacer has no servers. Your sign-in token goes **only** to `api.anthropic.com`. Update checks and anonymous crash reports happen only if you allow them. Full details are in [PRIVACY.md](PRIVACY.md).

## 🩺 Troubleshooting

| If you see… | Do this |
| :-- | :-- |
| "Claude Code sign-in not found" | Install Claude Code and run `claude` once to sign in |
| "Sign-in has expired" / 401 | Run `claude` once. Claude Code refreshes its own sign-in |
| "Keychain access was denied" | Click **Refresh** and choose **Always Allow** |
| Widgets are empty | Open Pacer once, then remove and re-add the widget |

Still stuck? [Report a problem](../../issues) and we'll take a look.

## 🛠️ Build from source

<details>
<summary><b>For developers: build, test and project layout</b></summary>
<br>

You may build the unmodified code only to check it (see the [license](LICENSE)). Needs Xcode 16 or later.

```sh
xcodebuild -project ClaudePulse.xcodeproj -scheme ClaudePulse -configuration Release -derivedDataPath DerivedData build
```

Run the unit tests (parsing, analytics, recommendations, formatting). They never launch the app or touch your Keychain:

```sh
xcodebuild test -project ClaudePulse.xcodeproj -scheme ClaudePulse -destination 'platform=macOS'
```

Signing settings are in `Config/Signing.xcconfig`. To sign with your own team, set `DEVELOPMENT_TEAM` and `APP_GROUP_ID = <TEAMID>.com.yahesh.claudepulse`.

| Folder | What's inside |
| :-- | :-- |
| `Shared/` | Models, history store, analytics, recommendation engine, rings and charts (app and widget) |
| `App/Services/` | Keychain credentials, endpoint client, status-line bridge, settings, notifications |
| `App/Views/` | Dashboard, menu bar popover, settings |
| `Widget/` | Small, medium and large widgets |
| `Tests/PacerTests/` | Unit tests |
| `docs/` | The website and status page (GitHub Pages) |
| `Casks/` | The Homebrew cask, updated by `Tools/release.sh` |

</details>

## 📄 License

Pacer is **free to use**, and its source code is public so you can see how it works. It is **not open source**: the code is © 2026 Yahesh M, all rights reserved.

| ✅ You can | ❌ You can't (without written permission) |
| :-- | :-- |
| Read the source code | Copy or reuse the code, designs or icon |
| Download the official app and use it, at home or at work | Modify it or build a new app from it |
| Build the unmodified code to check it | Rebrand, redistribute or sell it |

Full terms are in [LICENSE](LICENSE). Versions up to 1.5.0 were released under the MIT License, and copies of those keep their MIT terms.
---

<div align="center">

<br>

<a href="https://github.com/yaheshmaheshwaran">
  <img src="https://github.com/yaheshmaheshwaran.png" width="88" alt="Yahesh M">
</a>

<h1>✦ Built by Yahesh M ✦</h1>

<a href="https://github.com/yaheshmaheshwaran"><img src="https://img.shields.io/badge/Built_by-Yahesh_M-D97757?style=for-the-badge&logo=github&logoColor=white" alt="Built by Yahesh M"></a>
<a href="https://yaheshmaheshwaran.github.io/Claude-limit-tracker/"><img src="https://img.shields.io/badge/Pacer-for_Mac-C6A77C?style=for-the-badge&logo=apple&logoColor=white" alt="Pacer for Mac"></a>

<p><sub>Designed, developed and maintained by <b>Yahesh M</b> · © 2026 · All rights reserved</sub></p>

<p><sub>If Pacer helps you, a ⭐ on this repo helps others find it.</sub></p>

<img src="docs/assets/icon.png" width="36" alt="Pacer icon">

</div>
