# GIGABYTE Control Center for macOS

[简体中文](../README.md) · [MIT](../LICENSE)

An independent, unofficial Simplified Chinese desktop app for GIGABYTE monitors on Apple silicon Macs running macOS 14 or later.

[Download 2.0.0 for Apple silicon](https://github.com/supkamudy/gigabyte-monitor-control/raw/refs/heads/downloads/GIGABYTE-Control-Center-2.0.0-macOS-arm64.zip) · [SHA-256](https://github.com/supkamudy/gigabyte-monitor-control/raw/refs/heads/downloads/GIGABYTE-Control-Center-2.0.0-macOS-arm64.zip.sha256) · [Source for this build](https://github.com/supkamudy/gigabyte-monitor-control/tree/b98d618fc69903da0bf3856224780059bdfae384)

This local build is ad-hoc signed and has no Apple notarization. If macOS blocks launch, build from source using the steps below.

Connect the display directly and enable DDC/CI in its on-screen menu. The app checks the EDID manufacturer ID (`GBT`) and reads the display before enabling controls. Standard mode supports brightness, contrast, sharpness, hardware volume and mute when available. Input source is read-only. Controls depend on the monitor, firmware and connection. Some adapters do not pass DDC/CI through.

MO32U24 with product ID `0x3219` and the matching EDID model name also has joystick, input, KVM, picture and gaming controls. Only this monitor has been tested in person, with a subset of its features. Other model and multi-display tests use simulated devices. The app relies on private IOAVService interfaces that can change with macOS.

## Build and run

Install Apple's command line developer tools. Then run the following commands in a terminal.

```sh
git clone https://github.com/supkamudy/gigabyte-monitor-control.git
cd gigabyte-monitor-control
bash test.sh
bash build.sh
open "build/GIGABYTE Control Center.app"
```

Tests use synthetic EDIDs, mock displays and a local AppKit window. The build includes no extra drivers, bundled fonts or third-party packages.

## Controls

- Click the model name to switch displays. Press ⌘1 for home and ⌘R to rescan. A new connection may require selecting the display again.
- Release a slider to write. The app reads the result back. Volume and mute control the physical monitor.
- Press ⌘9 to save or apply a profile. Displays of the same model share profiles. Changes always require user action.
- Desktop changes have a 15-second preview. Mirroring or duplicate product IDs disable desktop mode changes.
- Eject USB storage before switching KVM or inputs. Use the physical controls to switch back if necessary. The down button on the MO32U24 main menu can turn the display off.

[Report compatibility](https://github.com/supkamudy/gigabyte-monitor-control/issues/new/choose) with the model, firmware, connection type and working controls. Omit serial numbers, raw EDIDs and personal information. The app has no telemetry.

GIGABYTE is a trademark of its owner. This project is independent of the manufacturer.
