# Contributing to Squad

Thank you for helping make **Squad** better!

## Prerequisites

- **macOS 15.0+** (Sequoia or newer)
- **Xcode 16+** (Swift 6 toolchain)

## Local Development Workflow

```bash
# Run the test suite
swift test --disable-sandbox

# Build, bundle, and ad-hoc sign Squad.app
./scripts/bundle.sh

# Run headless self-test diagnostics
build/Squad.app/Contents/MacOS/Squad --self-test

# Launch the app
open build/Squad.app
```

*(Note: If you run inside an environment where Xcode's default developer dir is not active, set `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`.)*

## Architecture Overview

- `sources/squad_core/` — Pure Swift models & services (`AgentDetector`, `HookEventManager`, `UsageMetricsService`, `ProjectRunnerManager`, `GhosttyConfig`, `KeybindEngine`, `TerminalScrollEngine`, `SettingsStore`, `SessionStore`). Keep UI-independent logic here so it stays covered by `SquadTests`.
- `sources/squad/` — SwiftUI + AppKit UI layer, `SquadTerminalView` (`SwiftTerm`), `WorkspaceViewModel`, `ServicesDashboardView`, `SidebarView`, `RightInspectorView`, and `SettingsWindowView`.
- `tests/squad_tests/` — Unit and process tests targeting `SquadCore`.
- `docs/` — Static website published to `https://squad.jorgeturbica.dev` via GitHub Pages.

## Guidelines

1. Keep directory names under the repository lowercase.
2. Add or update unit tests in `tests/squad_tests/` for any core model or service change.
3. Never hardcode local user paths, credentials, API keys, or tokens.
4. Ensure `swift test --disable-sandbox`, `./scripts/bundle.sh`, and `Squad --self-test` pass before opening a Pull Request.
