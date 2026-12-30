# MouseHover

[简体中文](README.md)

Native macOS menu bar utility: hover over files, folders, or any other UI element in an effective app for a configured delay, then perform a per-target single-click / double-click / right-click action. Optionally activates inactive windows on hover. Swift + AppKit, event-driven, no third-party dependencies.

## Features

- Menu bar only (`LSUIElement`), no Dock icon.
- Trigger key: any combination of `Option` / `Command` / `Control` / `Shift`, or explicit “No trigger key”.
- Hover delay: presets `200 / 300 / 500 / 800 ms`, custom `100–2000 ms`; no evaluation while the mouse is moving, starts after ~100 ms of stillness.
- Open-target checkboxes with an action per target (single-click / double-click / right-click):
  - Files (extension filter, default `Double-click`)
  - Folders (default `Double-click`)
  - Other UI elements: buttons, links, sidebar, path bar, toolbar, text rows, etc. (default `Single-click`)
- Effective apps: multi-select (Finder by default); empty list disables triggers; MouseHover itself and its settings window never trigger.
- Works anywhere, not limited to Finder’s content area.
- **Activate inactive window on hover** (off by default): resting on an inactive window of an effective app brings it to front without sending a click.
- Finder Back/Forward buttons auto-repeat while hovered and stationary (default `1000 ms`, range `200–5000 ms`).
- Cooldown only throttles re-entering the same target; different targets trigger immediately.
- Launch at login (`SMAppService.mainApp`), Chinese/English settings, Accessibility permission guidance.
- `CGEventTap` (`listenOnly`) never blocks system events; AX queries run off the main thread with debounce/cache.

## Build

Requires macOS 13+, Swift 5.9+, Xcode 15+.

```bash
./scripts/build_app.sh release   # build build/MouseHover.app and deploy to /Applications
./scripts/package_dmg.sh         # create build/MouseHover-1.0.0.dmg
./scripts/make_icon.sh           # regenerate Resources/MouseHover.icns
```

- Xcode: open `Package.swift` at the repo root and run the `MouseHover` scheme.
- The build script creates a local signing certificate `MouseHover Local Signing` in the login keychain so rebuilds keep the same code requirement and Accessibility permission survives. Override with `MOUSEHOVER_SIGN_IDENTITY`.
- Public distribution requires an Apple Developer Program **Developer ID Application** certificate and notarization:

```bash
xcrun notarytool store-credentials "mousehover-notary" \
  --apple-id "you@example.com" --team-id "TEAMID" --password "app-specific-password"

MOUSEHOVER_SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
NOTARY_PROFILE="mousehover-notary" ./scripts/package_dmg.sh 1.0.0
```

- Without a Developer ID, the DMG is signed with the local self-signed certificate and is only suitable for local/internal testing; other Macs get a Gatekeeper block and need manual “Open Anyway” or `xattr -dr com.apple.quarantine /Applications/MouseHover.app`.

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
| `hoverDelayMs` | `300` | Hover delay (100–2000 ms) |
| `autoRepeatIntervalMs` | `1000` | Back/Forward auto-repeat interval (200–5000 ms) |
| `effectiveBundleIDs` | `["com.apple.finder"]` | Effective app bundle identifiers |
| `openFiles` / `fileAction` | `true` / `doubleClick` | File target and action (`singleClick` / `doubleClick` / `rightClick`) |
| `openFolders` / `folderAction` | `true` / `doubleClick` | Folder target and action |
| `openOtherElements` / `otherAction` | `true` / `singleClick` | Other UI element target and action |
| `fileExtensions` | `[]` | File extension filter; comma/space separated, case/dot insensitive, empty = all |
| `activateInactiveWindow` | `false` | Activate inactive windows on hover |
| `launchAtLogin` | `false` | Launch at login |
| `language` | `zh-Hans` | `zh-Hans` / `en` |

Legacy keys (`openTarget`, `monitoredApp`, `triggerAction`, `openSidebarItems`, etc.) are migrated automatically.

## Known Limitations

- Finder folder double-click behavior follows Finder’s own preference (current window by default; may open a new window if configured).
- File/folder detection relies on the app’s AX `AXURL` / `AXDocument` (Finder list rows fall back to row children); elements without a file URL are treated as other UI elements.
- Any UI element in an effective app receives its configured action on hover (single-click by default), which may click unintended buttons; keep a trigger key and only add trusted apps.
- Back/Forward auto-repeat applies only to Finder Back/Forward buttons.
- The local self-signed certificate is not notarized; use Developer ID + notarization for public distribution.

## Tests

- **49** unit tests (state machine, trigger matching, target filter, action planning, settings persistence/migration):

```bash
swift test   # requires a full Xcode toolchain providing XCTest
```

- GitHub Actions: `.github/workflows/tests.yml` runs `swift test` and `swift build -c release` on push to `main`, PRs, and manual dispatch.
- Verified locally against real Finder with a test process: whole-row file/folder detection, window activation, path bar/sidebar/Back button single-click, rapid drill-down, Back button auto-repeat, slide pause, synthetic single/double-click.
- Not verified: `SMAppService` registration, multi-display/Stage Manager, full `xcodebuild` build.

## License

MIT, see [LICENSE](LICENSE).
