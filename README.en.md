# MouseHover

[简体中文](README.md)

**Click less. Save your fingers.**

A tiny macOS menu bar utility: hover in Finder (or other apps) and MouseHover performs the click for you — opening files, entering folders, pressing buttons, going Back/Forward, or activating windows.

## The Problem

- Sore fingers and wrists from double-clicking folders, mashing Back, and clicking the same buttons all day.
- MouseHover replaces repeated clicks with a short hover: hold `⌥ Option` and rest on a target for ~0.3 s.

## How It Works

- Hover a **file / folder** → double-click: files open in the default app; folders open in the current Finder window.
- Hover **buttons, sidebar, path bar**, etc. → single-click.
- Rest on Finder **Back / Forward** → repeats automatically (once per second by default).
- Trigger mode is selectable: **Dwell** (default, fires after resting), **Quick swipe** (fires immediately when you quickly wiggle left-right on the same target: gesture start and end must be on the same control and vertical drift must stay within one row; wide horizontal swipes work in list view), or **both**.
- Hover an **inactive window** (optional) → brings it to front without clicking.
- **Safety**: password fields and text inputs never trigger; Safe mode adds an extra 300 ms wait for buttons and other UI elements (on by default).
- **Global shortcut**: press once to enable, again to disable; a cursor ripple animation shows on trigger (no sound; menu bar icon stays unchanged).
- Everything is configurable in Settings: trigger key, hover delay (can differ for files / folders / other elements), actions, apps, menu bar icon, language, etc.
- The menu bar offers pause for 5/30 minutes or a custom duration and a diagnostics panel; a short What's New dialog appears after updates.

## Install

One-line install (recommended):

```bash
curl -fsSL https://raw.githubusercontent.com/linger1216/mouse-hover/main/scripts/install.sh | bash
```

Or manually: download the DMG from [Releases](https://github.com/linger1216/mouse-hover/releases/latest) and drag it to Applications.

Or Homebrew:

```bash
brew tap linger1216/mouse-hover https://github.com/linger1216/mouse-hover
brew install --cask mousehover
```

On first launch, enable MouseHover in **System Settings → Privacy & Security → Accessibility**.

## Defaults

| Item | Default |
| --- | --- |
| Trigger key | `⌥ Option` (combinations supported, or none) |
| Hover delay | `300 ms` (ignored while sliding; per-target overrides available) |
| Trigger mode | Dwell (quick swipe available) |
| Safe mode | On (+300 ms for other UI elements) |
| Trigger feedback | On (cursor ripple, can be disabled, silent) |
| Effective apps | Finder |
| Files / folders | Double-click |
| Other UI elements | Single-click |
| Back/Forward auto-repeat | `1000 ms` |
| Auto-update | Enabled (GitHub Releases) |

## Auto-Update

- Checks GitHub Releases at launch; the About page shows the current version, lets you check manually, watch download progress, install and relaunch; on failure you can retry or open the release page.
- First launch after an update shows the version and a short changelog.
- Releases provide a Universal DMG (default) plus separate `arm64` and `x86_64` DMGs.
- If the locally signed build is blocked by Gatekeeper on first install:
  ```bash
  xattr -dr com.apple.quarantine /Applications/MouseHover.app
  ```
  (The one-line installer handles this automatically.)

## Notes

- Requires Accessibility permission only; no network access or telemetry except update checks/downloads.
- macOS 13+, Universal Binary (arm64 + x86_64); measured idle CPU 0%, memory ~71 MB.
- Releases: version tags trigger GitHub Actions to build and verify all three DMG architectures; set Secrets `MOUSEHOVER_P12_BASE64` / `MOUSEHOVER_P12_PASSWORD` (see `scripts/export_signing_identity.sh`) so CI signs with the same certificate as local builds.
- MIT License · by lid.guan · [GitHub](https://github.com/linger1216/mouse-hover) · lid.guan@gmail.com
