# Security Policy

## Supported Versions

Squad currently tracks releases on `main` and the latest tagged `0.1.x` build:

| Version | Supported |
| ------- | --------- |
| `0.1.x` | Yes |
| `main`  | Yes |

## Local-First Security Model

Squad runs **100% locally** on macOS:
- Zero Squad backend servers, analytics, or telemetry.
- When optional local usage metrics are enabled, Squad reads local CLI logs/outputs (such as `~/.claude/projects/`, `agy usage --json`, or your existing local Claude Code Keychain item) solely to display usage rings on your machine.
- Project runners execute locally inside isolated `posix_spawn` process groups and never expose ports externally unless your own command binds to a non-localhost interface.

## Reporting a Vulnerability

Please **do not** open a public GitHub issue for security vulnerabilities.

Instead, use GitHub Private Vulnerability Reporting:
- Open an advisory at: https://github.com/turbica/squad/security/advisories/new

Include as much detail as possible (macOS version, reproduction steps, affected component, and potential impact). You can expect an acknowledgment within a few days.
