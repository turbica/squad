<p align="center">
  <img src="resources/app_icon_1024.png" width="112" height="112" alt="Squad icon" />
</p>

<h1 align="center">Squad</h1>

<p align="center">
  A lightweight, native macOS terminal workspace built around AI coding agents (<strong>Claude Code</strong>, <strong>Antigravity</strong>, <strong>Gemini CLI</strong>), inspired by <a href="https://cmux.com">cmux</a> and <a href="https://ghostty.org">Ghostty</a>.
</p>

<p align="center">
  <a href="https://squad.jorgeturbica.dev"><strong>squad.jorgeturbica.dev</strong></a> •
  <a href="https://github.com/turbica/squad/releases">Releases</a> •
  <a href="LICENSE">MIT License</a> •
  <a href="CONTRIBUTING.md">Contributing</a>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-15.0%2B-black?style=flat-square&logo=apple" alt="macOS 15+" />
  <img src="https://img.shields.io/badge/Swift-6.0-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift 6" />
  <img src="https://img.shields.io/badge/License-MIT-3B82F6?style=flat-square" alt="MIT License" />
</p>

---

Built natively with **SwiftUI + AppKit + [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm)** on macOS 15+. Zero Electron, zero background cloud services, and 100% free & open source.

## Key Features

- **Left Sidebar Workspace Manager (`⌘B`)**
  - Each tab hosts a real PTY shell rooted at a configurable project directory.
  - **Nestable Grouping**: Organize tabs by **Project Directory**, **Agent State** (`Waiting for Input`, `Running`, `Idle`, `None`), or nest both (**Project ▸ State** / **State ▸ Project**), plus **Flat** mode.
  - Quick state filters (`All`, `Waiting`, `Running`), search bar, Git branch & dirty counters, active server indicators, and compact footer subscription rings.
- **Full-Control Services Manager (`⌘⇧S`) & Project Runners (`⌘R`)**
  - Auto-detects dev servers and run commands (`package.json` npm/pnpm/bun/yarn, Maven/Gradle, `Package.swift`, `Cargo.toml`, `pubspec.yaml`, Django/FastAPI, `Makefile`, `docker-compose.yml`) plus custom user commands with per-service environment variables.
  - Runs project servers completely decoupled from AI agent terminal sessions inside native `posix_spawn` process groups.
  - Dedicated **Services Manager (`⌘⇧S`)** master-detail view across all projects with live `PID`, uptime clock, clickable local `http://localhost:<port>` badges, `Stop` / `Force Kill (SIGKILL)` / `Restart`, `Edit`, `Pin Primary`, `Duplicate`, and a searchable, error-filtered log console.
  - Resizable bottom **Servers Drawer (`⌘⇧R`)** with `Project` / `All` scope toggle right beneath the active terminal.
- **One-Click AI Agent Launchers & Live Usage Rings**
  - Launch **Claude Code**, **Antigravity (`agy`)**, **Gemini CLI**, or custom profiles directly in the active project directory with automatic terminal focus.
  - Dual compact progress rings in the sidebar footer with hover HUD showing live 5h/7d quotas and session token usage.
- **Agent State Detection & Alerts**
  - Process-tree + PTY output heuristic detection plus optional one-click **Claude Code** (`~/.claude/settings.json`) and **Gemini CLI** (`~/.gemini/settings.json`) hooks.
  - macOS notifications, optional sound alerts, Dock unread badge, and instant jump (`⌘⇧A`) to whichever agent is waiting for your input.
- **Splits, Full-Terminal Focus Mode & Buffer Search**
  - Horizontal (`⌘D`) and vertical (`⌘⇧D`) splits, draggable dividers, pane zoom (`⌘⇧↩`), **Full-Terminal Focus Mode (`⌘⇧F`)**, full `CLAUDE_CODE_NO_FLICKER=1` support, buffer search (`⌘F`), and double-click titlebar zoom.
- **Right Inspector (`⌘⇧E`)**
  - Dedicated project **File Explorer** with cached native macOS icons, Git status badges, `DispatchSource` auto-refresh, drag-and-drop path insertion into the terminal, and **Quick File Preview**.
- **Ghostty-Compatible Config & Themes**
  - Reads and writes `~/.config/squad/config` using Ghostty directives (`theme`, `dark:X,light:Y`, `font-family`, `font-size`, `cursor-style`, `background-opacity`, `keybind = trigger=action`), with one-click import from `~/.config/ghostty/config`.
  - 11 built-in themes plus custom Ghostty theme files from `~/.config/squad/themes/` or `~/.config/ghostty/themes/`.
- **Command Palette (`⌘⇧P`) & 7-Section Settings (`⌘,`)**
  - Keyboard-first search across actions, tabs, subscriptions, runners, groupings, and themes.

---

## Installation

### Option A: Build from Source (Recommended)

Requires **macOS 15+** and **Xcode 16+**.

```bash
git clone https://github.com/turbica/squad.git
cd squad
./scripts/bundle.sh
open build/Squad.app
```

To copy Squad into `/Applications`:

```bash
cp -R build/Squad.app /Applications/Squad.app
```

### Option B: Prebuilt Release Zip

Download the latest `Squad-*-macOS.zip` from [GitHub Releases](https://github.com/turbica/squad/releases), extract `Squad.app` into `/Applications`, and clear macOS quarantine once (releases use ad-hoc code signing without a paid Apple Developer ID):

```bash
xattr -cr /Applications/Squad.app
open /Applications/Squad.app
```

---

## Privacy & Local Data

Squad runs **100% locally** with zero telemetry, analytics, or external Squad servers. Depending on the features you enable, Squad reads local developer tool state on your Mac:

- **Squad settings & session state**: `~/Library/Application Support/Squad/` and `~/.config/squad/`
- **Claude Code metrics (optional)**: local session logs under `~/.claude/projects/` and OAuth usage endpoint using your existing local `Claude Code-credentials` Keychain entry
- **Antigravity / Gemini metrics (optional)**: `agy usage --json` CLI output and `~/.gemini/` local session metadata
- **Agent hooks (opt-in)**: optional notification hooks in `~/.claude/settings.json` and `~/.gemini/settings.json` pointing to `~/.config/squad/bin/squad-hook.sh`

Tokens and credentials are never persisted to Squad caches or logged.

---

## Default Ghostty-Style Keybindings

| Shortcut | Ghostty Action | Description |
| :--- | :--- | :--- |
| `Cmd+Shift+S` | `toggle_services_view` | Open / close Services Manager |
| `Cmd+R` | `run_project` | Start primary project server |
| `Cmd+Shift+R` | `toggle_runner_drawer` | Toggle bottom server logs drawer |
| `Cmd+Shift+X` | `stop_project_runner` | Stop active project server |
| `Cmd+T` | `new_tab` | New terminal tab |
| `Cmd+W` | `close_surface` | Close focused pane or tab |
| `Cmd+Shift+W` | `close_tab` | Close entire tab |
| `Cmd+D` | `new_split:right` | Split pane right |
| `Cmd+Shift+D` | `new_split:down` | Split pane down |
| `Cmd+Opt+Left/Right` | `goto_split:previous` / `next` | Focus adjacent split |
| `Cmd+B` | `toggle_sidebar` | Toggle left sidebar |
| `Cmd+Shift+E` | `toggle_inspector` | Toggle right inspector |
| `Cmd+Shift+F` | `toggle_fullscreen_terminal` | Full-terminal focus mode |
| `Cmd+Shift+Return` | `toggle_pane_zoom` | Zoom/restore active split pane |
| `Cmd+Shift+P` | `toggle_command_palette` | Open command palette |
| `Cmd+Shift+A` | `jump_waiting_agent` | Jump to waiting agent |
| `Cmd+F` | `find` | Find in terminal buffer |
| `Cmd+,` | `open_settings` | Open Settings window |
| `Cmd+Shift+,` | `reload_config` | Reload `~/.config/squad/config` |

---

## Development & Tests

```bash
# Run full unit & runner test suite
swift test --disable-sandbox

# Build bundle & run headless self-test
./scripts/bundle.sh
build/Squad.app/Contents/MacOS/Squad --self-test
```

See [CONTRIBUTING.md](CONTRIBUTING.md) for architecture details and PR guidelines.

---

## Acknowledgments & License

- Terminal emulation powered by [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm) (MIT).
- Workflow inspired by [cmux](https://cmux.com) and [Ghostty](https://ghostty.org).
- Licensed under the [MIT License](LICENSE).

*Disclaimer: Squad is an independent open-source project and is not affiliated with Anthropic or Google.*
