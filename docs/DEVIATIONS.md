# Deviations

Intended differences from a rule in GOAL.md, with the reason.

## Apple silicon only

`dist/KeepMySound.app` holds an arm64 binary and no Intel slice, as in the maker's other menu bar apps. Intel Macs top out at macOS 26, and the owner runs an Apple silicon Mac. To bring Intel back, add `--arch x86_64` to `scripts/bundle.sh` and test it on an Intel Mac, not under Rosetta.

## The minimum is macOS 13

`Signature.swift` calls `SMAppService` for Start at Login, which needs macOS 13. That file must stay the same in every app, so KeepMySound cannot go below macOS 13 until the shared standard changes. Its macOS 14 call, `NSApp.activate()`, resolves to the shadow in `apps/app/Sources/KeepMySound/Compatibility.swift`.

## Notification permission

The app asks for notification permission the first time a side is paused, never at launch. Without it, a paused side still shows in the menu, and the menu's Apply Now still resumes it, but no banner with Undo appears. The goal's "no permission" means no microphone permission: the app reads device names and uids, never audio.

## An empty list leaves a side alone

A ranked list that names no connected device leaves whatever macOS picked, so unplugging the owner's favorite device never silences the Mac or fights macOS. When it returns, the next look selects it again.

## Defaults are matched by name before a uid is known

The standard lists name the ROBOT RB220 and the FIFINE K678 Microphone by name only, because their uids are unknown until the first run on the owner's Mac. The first look that sees a device by that name saves its uid, and the match runs on the uid from then on. A device that returns under a new uid is pointed at the new one the same way.

## Linux tests

The core imports only Foundation, so `swift test` runs on Linux and the orb half of the gate runs it when it finds a Swift 6.2 toolchain. The Core Audio, AppKit and notification code only builds on a Mac.
