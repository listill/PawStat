<h1 align="center">PawStat</h1>

<p align="center">
  <strong>Native macOS hardware monitor &amp; 2.5D pixel desk pet</strong><br/>
  Swift 6 · Apple Silicon · Zero <code>sudo</code> · Local-only
</p>

<p align="center">
  <a href="https://github.com/listill/PawStat/actions/workflows/ci-and-release.yml"><img src="https://github.com/listill/PawStat/actions/workflows/ci-and-release.yml/badge.svg" alt="CI" /></a>
  <a href="https://github.com/listill/PawStat/blob/main/LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0-2563EB?style=flat-square" alt="License: GPL-3.0" /></a>
  <img src="https://img.shields.io/badge/macOS-14.0%2B-111827?style=flat-square" alt="macOS 14.0+" />
  <img src="https://img.shields.io/badge/Swift-6.0-F05138?style=flat-square" alt="Swift 6.0" />
</p>

<p align="center">
  <strong>English</strong> | <a href="./README.zh-CN.md">简体中文</a>
</p>

<p align="center">
  <img src="./docs/screenshots/cozy-room.png" alt="PawStat Cozy 2.5D Pixel Room" width="100%" />
</p>

---

## Overview

PawStat is a native Swift menu bar monitor paired with a 2.5D pixel pet that reacts to what your Mac is actually doing.

Everything runs locally with no `sudo`, no Electron, and no cloud account. Rendering and high-frequency updates pause automatically when the popover and control window are closed. Built-in English and Simplified Chinese UI can be switched live in Settings.

---

## Screenshots

<p align="center">
  <img src="./docs/screenshots/menubar-cascade.png" alt="PawStat Menu Bar Strip & 3-Level Cascading Hardware Inspector" width="100%" />
</p>

<table>
  <tr>
    <td width="50%">
      <img src="./docs/screenshots/hardware-details.png" alt="PawStat Hardware Telemetry Dashboard" width="100%" />
      <p align="center"><sub><b>Hardware Telemetry</b> — CPU/GPU curves, unified memory, SMC sensors &amp; fan curves</sub></p>
    </td>
    <td width="50%">
      <img src="./docs/screenshots/pet-workshop.png" alt="PawStat Pet Workshop & On-Device Photo Studio" width="100%" />
      <p align="center"><sub><b>Pet Workshop</b> — 14 presets, appearance editor &amp; on-device Vision photo matching</sub></p>
    </td>
  </tr>
</table>

---

## Features

| Area | What's Included |
| --- | --- |
| **Menu Bar & Telemetry** | Customizable menu bar strip (CPU P/E cores, GPU, memory pressure, disk I/O, network speed, battery, Bluetooth devices like AirPods/keyboards/mice, SMC temps & fan RPM, Apple Silicon `IOReport` watts) with notch-safe layout |
| **Process & Activity Tracking** | Grouped per-app CPU/memory view, automatic detection for coding, local LLMs, builds, and media playback, plus custom process rules & triggers |
| **2.5D Pixel Room & Desk Pet** | Interactive room rendered via double-buffered `IOSurface`, floating desktop pet, optional menu bar live-activity pill, room themes/decor, badges, and PNG weekly/30-day reports |
| **Pet Workshop** | 14 built-in presets, fur/accessory editor, and on-device photo-to-pixel-pet matching using Apple Vision + CIE-Lab K-Means (photos stay in memory and are never saved or uploaded) |
| **Utilities** | Threshold alerts (temp, memory, disk, runaway processes, long-task completion), Pomodoro timer with ambient sounds, terminal CLI (`PawStatHost`), and a macOS ScreenSaver target (`PawStatScreenSaver`) |

---

## Install

Requires **macOS 14.0+** (built primarily for Apple Silicon).

### Option 1: Homebrew (Recommended)

```bash
brew install --cask listill/tap/pawstat
xattr -cr /Applications/PawStat.app
```

> `xattr -cr` clears the macOS Gatekeeper quarantine flag once for ad-hoc signed open-source builds. If Homebrew prompts to trust a third-party tap on first use, run `brew trust listill/tap` first.

### Option 2: Download from Releases

1. Download the latest `PawStat-<version>-arm64.dmg` from [Releases](https://github.com/listill/PawStat/releases).
2. Drag `PawStat.app` into `/Applications`.
3. Because this project is open-source and not signed with a paid Apple Developer ID certificate, macOS Gatekeeper will warn on first launch. Clear the quarantine flag once:

```bash
xattr -cr /Applications/PawStat.app
```

Alternatively, open **System Settings → Privacy & Security** and click **Open Anyway**.

### Option 3: Build from Source

Requires **Xcode 16+ / Swift 6.0+**.

```bash
git clone https://github.com/listill/PawStat.git
cd PawStat

swift test
swift build -c release --product PawStatMac
.build/release/PawStatMac
```

To package a local `.app` bundle and `.dmg` (ad-hoc signed):

```bash
./scripts/package-app.sh
```

Output is written to `dist/PawStat.app` and `dist/PawStat-<version>-<arch>.dmg`.

<details>
<summary><b>Terminal CLI (<code>PawStatHost</code>)</b></summary>

```bash
swift run PawStatHost --once   # Single snapshot
swift run PawStatHost --json   # JSON output
```

</details>

---

## Tech Stack & Layout

- **Stack**: Swift 6, SwiftUI, AppKit, CoreGraphics / `IOSurface`, Mach / BSD / IOKit, `IOReport`, SMC, Vision
- **Targets**: `PawStatCore` (models, 30-day history, rules), `PawStatCollector` (hardware collectors & on-device photo analyzer), `PawStatPixelScene` (2.5D renderer & PNG reports), `PawStatMacApp` (menu bar & UI), `PawStatHostCLI`, `PawStatScreenSaver`, `PawStatFanHelper`

---

## License

Released under the [**GNU General Public License v3.0 (GPL-3.0)**](./LICENSE).

<p align="center">
  <sub>© 2026 <a href="https://github.com/listill">listill</a> · <a href="./LICENSE">GPL-3.0</a></sub>
</p>
