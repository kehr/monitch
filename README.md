<div align="center">
  <img src="docs/assets/monitch-icon.png" width="128" alt="Monitch app icon">
</div>

# Monitch

[![Check](https://github.com/kehr/monitch/actions/workflows/check.yml/badge.svg)](https://github.com/kehr/monitch/actions/workflows/check.yml)

Monitch is a native Swift menu bar app for switching external display inputs on macOS. The name combines **monitor** and **switch**.

<div align="center">
  <img src="docs/assets/monitch-preview.gif" width="880" alt="Animated preview of Monitch switching a display between USB-C and HDMI sources on macOS">
</div>

Monitch uses DDC/CI to switch inputs such as USB-C and HDMI without keeping BetterDisplay running or relying on an external `m1ddc` process.

## How Monitch works

```mermaid
flowchart LR
    user(["User"]) --> action["Menu choice<br>Settings edit<br>Global shortcut"]
    events["Display changes<br>System wake<br>5-second refresh"] --> store
    action --> store

    subgraph app["Monitch"]
        store["DisplayStore<br>State orchestration<br>Busy and confirmation state"]
        settings[("UserDefaults<br>Local display and shortcut settings")]
        backend["NativeDisplayBackend<br>Display scan<br>Input selection"]
        core["MonitchCore<br>EDID identity<br>DDC protocol parsing<br>Model profiles"]
    end

    store --> backend
    store --> settings
    backend --> core
    backend --> io["Apple Silicon IOAVService<br>Private IOKit interface"]
    io --> ddc["I2C / DDC/CI<br>VCP input control 0x60"]
    ddc --> display["External display"]
    display -- "Current-input read-back" --> io
    backend -- "Display snapshot" --> store
```

After a switch request, Monitch waits for the display to resynchronize, scans again, and reads VCP input `0x60` back before marking the change as confirmed. This is why a physical input change can briefly show a black screen.

## Features

- Automatic discovery of external displays, with display-configuration, wake, and 5-second refresh monitoring.
- Input switching from the menu bar, with per-display names, codes, visibility, and current-input state.
- Native DDC/CI communication.
- Global shortcuts bound directly to inputs, plus configurable input rotation.
- Shortcut editing with independent `⌃`, `⌥`, `⇧`, and `⌘` keycaps. Hover shows the full combination; recording rejects duplicates.
- Explicit states for failed reads, displays that cannot be controlled, and unsupported per-port signal detection.
- Status dots, current-input markers, source metadata, and DDC codes in the settings input rows.
- A fixed-size, macOS-style settings panel with shared alignment for target pickers and editor fields.

## Requirements

- Apple Silicon Mac
- macOS 14 or later
- A display and connection path that supports DDC/CI
- DDC/CI enabled in the display's own menu

USB-C docks, adapters, built-in HDMI ports, and display firmware can affect compatibility. There is no guarantee that every connection supports control.

Built-in displays do not participate in input switching. Virtual displays, AirPlay displays, and other targets without controllable physical inputs cannot be switched.

## Build and use

Install Xcode with a Swift 6 toolchain and XcodeGen, then run:

```sh
brew install xcodegen
```

```sh
make build
open build/DerivedData/Build/Products/Debug/Monitch.app
```

The app runs only in the menu bar and has no Dock window.

1. Click the display icon in the menu bar and wait for the first scan.
2. Expand a display and click the input to use.
3. Open **Settings** to bind shortcut 1 and shortcut 2 to display inputs and to choose the rotation target.
4. In **Global Shortcuts**, click the keycap group and press the desired combination. Press `Esc` to cancel.
5. Use the new shortcut. The menu shows the system shortcut representation.

| Default shortcut | Action |
| --- | --- |
| `⌃⌥⌘1` | Switch to the input bound to shortcut 1 |
| `⌃⌥⌘2` | Switch to the input bound to shortcut 2 |
| `⌃⌥⌘0` | Rotate through configured inputs |

Rotation includes every visible input, including ports without a connected source. Hide unused default inputs in Settings before using rotation. When the current input is unknown, Monitch does not guess a rotation direction. A brief black screen during resynchronization is normal physical input-switching behavior.

## Compatibility and status

The known tested display is a PHL27E1N5900R with HDMI `17`, USB-C `21`, and DisplayPort `15`. HDMI and USB-C round trips have been verified; DisplayPort has not been tested with an active source.

Other display models use DDC capabilities and current-input reads when available, and users can configure input codes manually. Capability lists can be inaccurate, so they do not guarantee that a candidate input exists.

**Per-port video signal detection is not implemented.** A selected DDC input or successful DDC communication does not prove that another port has video.

Monitch uses the private `IOAVService` interface, so future macOS updates can affect compatibility. This version does not promise Mac App Store distribution. Build products are ad-hoc signed and are not Developer ID notarized.

## Privacy

Monitch does not use the network, upload data, or include telemetry or crash reporting.

Configuration is stored locally in `UserDefaults` for the current user. It can include display identity metadata, connection paths, custom input names and DDC codes, target selections, and shortcut settings.

The following keys are used:

- `displayConfigurations`
- `shortcutBindings`
- `shortcutCombinations`
- `shortcutTarget`

Removing these keys removes the app's local configuration.

## Development

Install Xcode with a Swift 6 toolchain and XcodeGen. From the repository root, run:

```sh
make generate
make lint
make test
make build
make dev
make package MONITCH_CONFIGURATION=Release
make docs-assets
make clean
```

`make package` creates `dist/Monitch.zip`. Build output is written to `build/build.log`. `make test` uses Swift Testing and discovers tests from `Tests/MonitchCoreTests/`.

Open `Monitch.xcodeproj` in Xcode and select the shared `Monitch` scheme. `project.yml` is the project definition source; regenerate and commit the Xcode project after changing target or module structure.

Debug, Staging, and Release map to development, prerelease, and production configuration. For example:

```sh
make build MONITCH_CONFIGURATION=Staging
```

Device configuration is keyed by display identity and the Mac's physical connection path. Reconnecting to another Mac port may require selecting shortcut targets and configuration again.

Local signing overrides can be placed in ignored `Config/Local.xcconfig`; see `Config/Local.xcconfig.example`. `.env.example` records optional variables but `.env` is not loaded automatically. Build and cache products are not tracked.

## Native diagnostics

```sh
make probe
swift run MonitchProbe list
swift run MonitchProbe set '<display-id>' 17
```

`list` is read-only. `set` performs a real display write and requires an explicit display ID and input code; success means that the request was sent, not that the picture changed.

Set `MONITCH_DDC_TRACE=1 swift run MonitchProbe list` to inspect raw packets when necessary. Before opening a public issue, remove device serial numbers, complete EDID data, personal paths, hostnames, and unrelated logs.

## Project structure

| Path | Purpose |
| --- | --- |
| `App/` | Menu bar, settings, state management, and global shortcuts |
| `Sources/MonitchCore/` | Domain models, protocol parsing, and model profiles |
| `Sources/MonitchDDC/` | Native device discovery and DDC communication |
| `Sources/MonitchProbe/` | Native diagnostics entry point |
| `Tests/MonitchCoreTests/` | Protocol and device identity tests |
| `Config/` | Build configurations |
| `docs/assets/` | README icon and animated preview |
| `docs/features/` | Feature records in Chinese |
| `scripts/` | Repository maintenance and asset scripts |
| `docs/standards/` | Engineering standards in English |

## Community, security, and license

Use [GitHub Discussions](https://github.com/kehr/monitch/discussions) for questions and setup help. Use the issue templates for bugs, display compatibility reports, and feature requests. Packaging and release downloads are available from [GitHub Releases](https://github.com/kehr/monitch/releases).

See [contributing guidance](CONTRIBUTING.md), [engineering standards](docs/standards/README.md), [security reporting](SECURITY.md), the [Code of Conduct](CODE_OF_CONDUCT.md), the [changelog](CHANGELOG.md), and [third-party notices](THIRD_PARTY_NOTICES.md).

Monitch is released under the [MIT License](LICENSE).
