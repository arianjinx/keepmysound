---
name: verify
description: Checks KeepMySound's switching rules and packaged app. Use to check the one thing a change to apps/app/Sources/, scripts/bundle.sh or apps/app/assets/ touched, and when asked to prove KeepMySound keeps the preferred devices.
---

# Verify KeepMySound

The rules are pure Swift in `KeepMySoundCore`, so `swift test --package-path apps/app` proves them on any machine with Swift 6.2, Linux included. The `Scenario` suite is the owner's own setup and must stay green. The Core Audio, menu and Settings code only builds on a Mac.

## Run

```sh
scripts/where            # prints the machine, its size, Xcode and missing variables
scripts/verify.sh        # the gate: Linux half on cloud VMs/orbs, full tests and release build on Mac
scripts/score --no-gate  # R1 to R3, then R2 rebuilds the package (Mac for R2; Linux with Swift 6.2 for R1/R3)
scripts/bench            # R4 to R6, with two real output devices and the installed copy quit
scripts/compare 20 KeepMySound <rival>...   # R7, each app running
```

## What a person still checks on the Mac

- The menu bar icon, the menu text and the Settings window in light and dark mode.
- Plug and unplug the FIFINE and the ROBOT. The default output and alert sound return to the ROBOT and the input to the FIFINE within about a second. The ROBOT's mic never becomes the input while the FIFINE is plugged in.
- Pick another output in System Settings > Sound. It must hold. Plug a device in or out, and the lists apply again.
- Pause in the menu stops switching, and the icon changes.
- Make a device keep taking the output (AirPods in and out): after 3 retakes in 30 s, one notification with Undo appears, and Undo takes the sound back.
- Put the Mac to sleep and wake it with a monitor attached. The output returns to the ROBOT.
- No microphone permission prompt ever appears. The notification prompt appears at most once.
