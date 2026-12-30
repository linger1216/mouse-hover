# MouseHover

[简体中文](README.md)

Native macOS menu bar utility: hover over files, folders, or any other UI element in an effective app for a configured delay, then perform a per-target single-click / double-click / right-click action. Optionally activates inactive windows on hover. Swift + AppKit, event-driven, no third-party dependencies.

## Features

- Menu bar only (`LSUIElement`), no Dock icon.
- Trigger key: any combination of `Option` / `Command` / `Control` / `Shift`, or explicit “No trigger key”; optional “Strict matching” (no extra modifiers).
- Hover delay: presets `200 / 300 / 500 / 800 ms`, custom `100–2000 ms`; no evaluation while the mouse is moving, starts after ~100 ms of stillness.
- Open-target checkboxes with an action per target (single-click / double-click / right-click):
  - Files (extension filter, default `Double-click`)
  - Folders (default `Double-click`)
  - Other UI elements: buttons, links, sidebar, path bar, toolbar, text rows, etc. (default `Single-click`)
- Effective apps: multi-select (Finder by default) with searchable installed-app picker, file picker, running apps, `.app` drag-and-drop, an “All apps” wildcard, and per-app action overrides (global / disabled / single / double / right-click); empty list disables triggers; MouseHover itself and its settings window never trigger.
- Works anywhere, not limited to Finder’s content area.
- **Activate inactive window on hover** (off by default): resting on an inactive window brings it to front without clicking; options for “any app (ignore Effective Apps)” and “continue with target action after activation”; a 0.5 s post-activation grace period prevents accidental clicks.
- Finder Back/Forward buttons auto-repeat while hovered and stationary (default `1000 ms`, range `200–5000 ms`).
- Cooldown only throttles re-entering the same target; different targets trigger immediately.
- Global enable/disable shortcut: record/clear in settings; press once to enable, again to disable (works anywhere; requires at least one modifier).
- Auto-update: silent GitHub Release check at launch (menu hint when a newer tag exists); the About page shows the current version and provides “Check for Updates” / “Download & Install”, replacing the app and relaunching automatically.
- First launch after an update shows a short What's New dialog (version + changelog, once per version).
- Menu bar quick controls: status summary, pause 5/30 minutes, resume, activation toggle, hover-delay presets, permission/event-tap status and distinct icon states.
- JSON config export/import, reset to defaults; launch at login (`SMAppService.mainApp`), Chinese/English settings, Accessibility permission guidance.
- `CGEventTap` (`listenOnly`) never blocks system events; AX queries run off the main thread with debounce/cache.

## Build

Requires macOS 13+, Swift 5.9+, Xcode 15+.

```bash
./scripts/build_app.sh release   # build build/MouseHover.app and deploy to /Applications
./scripts/package_dmg.sh         # create build/MouseHover-<version>.dmg
./scripts/make_icon.sh           # regenerate Resources/MouseHover.icns
./scripts/bump_version.sh        # increment patch version (0.1.0 -> 0.1.1)
```

- Xcode: open `Package.swift` at the repo root and run the `MouseHover` scheme. Builds a Universal Binary (arm64 + x86_64) by default, writes the version into `Info.plist`, and uses the app icon as the DMG volume icon.
- The build script creates a local signing certificate `MouseHover Local Signing` in the login keychain so rebuilds keep the same code requirement and Accessibility permission survives. Override with `MOUSEHOVER_SIGN_IDENTITY`.
- Public distribution requires an Apple Developer Program **Developer ID Application** certificate and notarization:

```bash
xcrun notarytool store-credentials "mousehover-notary" \
  --apple-id "you@example.com" --team-id "TEAMID" --password "app-specific-password"

MOUSEHOVER_SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
NOTARY_PROFILE="mousehover-notary" ./scripts/package_dmg.sh 0.1.0
```

- Without a Developer ID, the DMG is signed with the local self-signed certificate and is only suitable for local/internal testing; other Macs get a Gatekeeper block and need manual “Open Anyway” or `xattr -dr com.apple.quarantine /Applications/MouseHover.app`.

## Release & Auto-Update

- Version format is `0.1.x`; the tag is the version (`0.1.0`, `0.1.1`, …) with the patch number incremented on each release. `./scripts/bump_version.sh` updates `Resources/Info.plist`.
- Auto-update reads `tag_name` and the `.dmg` asset from `https://api.github.com/repos/linger1216/mouse-hover/releases/latest`: if newer, it downloads, verifies the signature, replaces the current `.app`, and relaunches.
- Recommended local release flow (stable local signing certificate keeps Accessibility permission across updates):

```bash
./scripts/bump_version.sh
./scripts/package_dmg.sh
gh release create 0.1.1 build/MouseHover-0.1.1.dmg --title 0.1.1 --notes "MouseHover 0.1.1"
```

- Alternatively push a version tag (e.g. `0.1.1`); `.github/workflows/release.yml` builds and creates a GitHub Release with the DMG asset. Note: the local certificate generated on a CI runner differs from previous builds, so Accessibility permission may need to be re-granted after an auto-update; use a stable signing identity for public releases.

## Homebrew

A ready-to-use cask is provided at `Casks/mousehover.rb`. Publish the first GitHub Release (tag is the plain version, e.g. `0.1.0`) first:

```bash
# Use this repository directly as a tap
brew tap linger1216/mouse-hover https://github.com/linger1216/mouse-hover
brew install --cask mousehover
```

- After packaging a new version, run `./scripts/update_cask.sh` to sync the cask `version` and `sha256`.
- For a shorter tap command (`brew tap linger1216/tap && brew install --cask mousehover`), create a GitHub repository named `homebrew-tap` (or `homebrew-mouse-hover`) and place `Casks/mousehover.rb` there.
- To submit to official `Homebrew/homebrew-cask`, fork it, add `Casks/m/mousehover.rb`, run `brew audit --cask --new mousehover` and `brew style`, then open a PR. Official inclusion requires project notability (stars/forks/downloads) and a stable release asset URL.
- Homebrew does not replace Apple notarization: unsigned/unnotarized builds may still need `--no-quarantine` on first launch:
  ```bash
  brew install --cask --no-quarantine mousehover
  ```
  Accessibility permission is still granted manually in System Settings; a stable signing identity keeps it across auto-updates.

## Permissions

Only **Accessibility** is required; Automation (Apple Events) is not used:

1. The app prompts on first launch; when not granted it does not crash and shows warnings in the menu and settings.
2. Manual path: **System Settings → Privacy & Security → Accessibility**, click `+` and add `/Applications/MouseHover.app`.
3. After granting, click the menu bar icon or “Recheck” in settings to start the event tap. No permission polling.

## Usage

Default: hold `⌥ Option` and hover over a file/folder for `300 ms`.

- Actions are configured per target under “Open Target” and are delivered as synthetic `CGEvent` mouse events at the cursor.
- Normal actions run only when the frontmost app is in “Effective Apps”; with “Activate inactive window on hover” enabled, hovering an inactive window of an effective app activates that window.
- Sliding, leaving the target, releasing the trigger key, dragging, or switching the frontmost app cancels pending triggers.
- Effective delay ≈ `100 ms` settle + hover delay.
- A fired target does not refire until you leave it; cooldown only blocks re-entering the same target within `1 s`.

## Configuration

Stored in `UserDefaults` (`com.mousehover.app`), applied immediately.

| Key | Default | Description |
| --- | --- | --- |
| `enabled` | `true` | Master switch |
| `triggerModifiers` | `Option` | Modifier combination; empty = no trigger key |
| `strictTriggerModifiers` | `false` | Strict matching (no extra modifiers) |
| `hotkeyKeyCode` / `hotkeyModifiers` | `-1` / `0` | Global enable/disable shortcut (keyCode and modifier bits; -1 = unset) |
| `hoverDelayMs` | `300` | Hover delay (100–2000 ms) |
| `autoRepeatIntervalMs` | `1000` | Back/Forward auto-repeat interval (200–5000 ms) |
| `effectiveBundleIDs` | `["com.apple.finder"]` | Effective app bundle identifiers |
| `effectiveAllApps` | `false` | All apps effective (MouseHover and loginwindow still excluded) |
| `appActionOverrides` | `{}` | Per-app action override: `disabled` / `singleClick` / `doubleClick` / `rightClick` |
| `openFiles` / `fileAction` | `true` / `doubleClick` | File target and action (`singleClick` / `doubleClick` / `rightClick`) |
| `openFolders` / `folderAction` | `true` / `doubleClick` | Folder target and action |
| `openOtherElements` / `otherAction` | `true` / `singleClick` | Other UI element target and action |
| `fileExtensions` | `[]` | File extension filter; comma/space separated, case/dot insensitive, empty = all |
| `activateInactiveWindow` | `false` | Activate inactive windows on hover |
| `activateAnyAppWindow` | `false` | Activate inactive windows of any app (ignore Effective Apps) |
| `continueActionAfterActivation` | `false` | Continue with the target action after activation |
| `launchAtLogin` | `false` | Launch at login |
| `language` | `zh-Hans` | `zh-Hans` / `en` |

Legacy keys (`openTarget`, `monitoredApp`, `triggerAction`, `openSidebarItems`, etc.) are migrated automatically.

## Known Limitations

- Finder folder double-click behavior follows Finder’s own preference (current window by default; may open a new window if configured).
- File/folder detection relies on the app’s AX `AXURL` / `AXDocument` (Finder list rows fall back to row children); elements without a file URL are treated as other UI elements.
- Any UI element in an effective app receives its configured action on hover (single-click by default), which may click unintended buttons; keep a trigger key and only add trusted apps.
- Back/Forward auto-repeat applies only to Finder Back/Forward buttons.
- The local self-signed certificate is not notarized; use Developer ID + notarization for public distribution. Auto-update requires a `.dmg` asset in GitHub Releases; preserving Accessibility permission across versions requires a stable code-signing identity.

## Tests

- **74** unit tests (state machine, strict trigger matching, target filter, action planning, global hotkey, settings persistence/migration/import-export, HoverMonitor timing/pause/activation/auto-repeat/per-app overrides, update version comparison/Release parsing/download/install replacement, changelog dialog logic):

```bash
swift test   # requires a full Xcode toolchain providing XCTest
```

- GitHub Actions:
  - `.github/workflows/tests.yml`: runs `swift test` and a release build on push to `main`, PRs, and manual dispatch.
  - `.github/workflows/release.yml`: builds and publishes a GitHub Release with the DMG asset on version tags (skips if the Release already exists), and uploads an Actions artifact.
- Verified locally against real Finder with a test process: whole-row file/folder detection, window activation, path bar/sidebar/Back button single-click, rapid drill-down, Back button auto-repeat, slide pause, synthetic single/double-click.
- Settings smoke: three tabs, per-app override, All Apps, strict matching, window activation sub-options, app picker, and English switch.
- Not verified: `SMAppService` registration, multi-display/Stage Manager, full `xcodebuild` build.

## License

MIT, see [LICENSE](LICENSE).
