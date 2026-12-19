# AI Usage

**English** · [한국어](README.ko.md)

See how much of your **Claude Code** and **Codex** subscriptions you’ve used and when each limit resets. AI Usage runs as a Windows desktop widget or a macOS menu bar app.

[Download for Windows](https://github.com/hideface/ClaudeUsageWidget/releases/latest) · [Install on macOS](#macos) · [Release notes](https://github.com/hideface/ClaudeUsageWidget/releases)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="macos/docs/images/panel-dark-en.png">
  <img src="macos/docs/images/panel-light-en.png" alt="Claude Code and Codex weekly and five-hour usage side by side on macOS" width="560">
</picture>

*macOS panel with sample data. [Dark mode](macos/docs/images/panel-dark-en.png) · [Settings](macos/docs/images/settings-light-en.png)*

## Get started

Sign in to Claude Code, Codex, or both with a subscription account. Codex needs a CLI that supports `codex app-server`. API keys alone do not provide subscription limits.

### Windows

1. Download `AIUsage-Setup-1.8.0.exe` from [Releases](https://github.com/hideface/ClaudeUsageWidget/releases/latest). The ZIP contains the same installer.
2. Run the installer on Windows 10 version 1809 or later, or Windows 11. It installs for your account without administrator privileges. The installer is unsigned, so SmartScreen may show a warning.
3. Right-click the widget to choose **Services**, **Size**, or **AI usage alerts**. Drag the widget to move it. Click a ring to switch between time remaining and the local reset time.

Compact mode uses horizontal bars. The taskbar summary sits beside the system tray and hides during full-screen apps and presentations. Vertical taskbars are unsupported.

### macOS

Requires macOS 14 or later and Swift 6 (Xcode 16 or Command Line Tools 16 or later). Build from source in Terminal.

```bash
git clone https://github.com/hideface/ClaudeUsageWidget.git
cd ClaudeUsageWidget/macos
scripts/build-app.sh --run
```

Click the menu bar item to open the panel. Right-click it for **Settings**. If you previously launched ClaudeUsageBar at login, replace its old entry with `~/Applications/AI Usage.app` in System Settings → General → Login Items & Extensions.

## Reading the numbers

<img src="macos/docs/images/menubar-light-en.png" alt="Full and weekly-only menu bar summaries" width="210">

Each number is a percentage **used**. Read left to right after each logo.

| Service | First | Second | Third |
| --- | --- | --- | --- |
| Claude Code | 5-hour | Weekly | Highest model-specific weekly usage, if available |
| Codex | 5-hour | Weekly | — |

- **Auto** shows the services with available limits. If neither is available, check the connection messages in both columns. Choose **Claude only**, **Codex only**, or **Claude + Codex** to override it.
- **AI usage alerts** track each service independently. Defaults are 85% warning and 95% critical. You can also get an alert if usage is on pace to hit a limit within an hour. Extra credit alerts and today’s token count apply to Claude only.
- **Language** defaults to Korean on Korean systems and English elsewhere. Right-click the widget or menu bar item and choose **언어 / Language** to switch at any time.

## Data and credentials

Usage refreshes every three minutes by default. You can choose 2, 3, 5, or 10 minutes. Rate limiting triggers progressively longer waits.

- **Codex** manages sign-in through its CLI. The app requests subscription windows via [account/rateLimits/read](https://developers.openai.com/codex/app-server/).
- **Claude Code** uses an unofficial usage endpoint that can change. Windows can refresh expired credentials and write them back to `%USERPROFILE%\.claude\.credentials.json`. It creates a `.widget-bak` backup on the first write. Disable **Refresh expired Claude tokens** to prevent this. macOS reads credentials without modifying them and can use recent Claude Desktop usage history.
- The Claude token counter reads local session logs every 10 seconds. It does not determine subscription percentages. App settings and caches retain their original locations under `%LOCALAPPDATA%\ClaudeUsageWidget` and `~/Library/Application Support/ClaudeUsageBar/`.

## Development

Windows uses PowerShell 5.1 and WinForms. Run `./tests/windows.ps1` in PowerShell for offline logic checks. To build the Windows installer on Debian or Ubuntu, run these commands from the repository root.

```bash
sudo apt install gcc-mingw-w64-x86-64 binutils-mingw-w64-x86-64 nsis
./build.sh
```

For macOS, run `swift test` in `macos/`. To generate screenshots without querying accounts, build the app and run `"$HOME/Applications/AI Usage.app/Contents/MacOS/AI Usage" --snapshot out --sample-language en`.
