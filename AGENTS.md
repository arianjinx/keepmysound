# keepmysound

KeepMySound is a macOS menubar app that keeps your preferred speakers, microphone and alert-sound device selected. It holds three ranked lists by device UID, and when another device connects or takes over, it switches the default back. It is one native Swift binary: no runtime beside AppKit and Core Audio.

Kind: native Swift, a SwiftPM macOS menu-bar app in `apps/app` of a Bun workspace, because it is an AppKit status item that talks to Core Audio. Early: there is no `LAUNCH.md`, no launch date and no paying user. The repository is private until the owner makes it public.

- `apps/app/Sources/KeepMySoundCore/`: the pure model, which imports only Foundation, so `swift test` runs it on Linux. `Ranking.swift` ranks devices (name fallback when a device returns under a new uid, HDMI and DisplayPort never win unless ranked). `Enforcer.swift` is the one value that decides every switch from snapshots and a clock: manual pick holds until the set of devices changes, pause, and the fight guard. A default that moves within `Enforcer.echo` (3 s) of a device coming or going, or an input that moves to the device the output just moved to, is macOS's doing, not a manual pick, whether Core Audio reports it in the same look or the next. `FightGuard.swift` allows 3 retakes in 30 s, then pauses the side. `Switching.swift` writes, reads back and retries once after 0.5 s. `Settings.swift` holds the standard lists.
- `apps/app/Sources/KeepMySound/HAL.swift`: every Core Audio call. It listens on the system object only: the device list, the three defaults and the service restart. There is no listener on any device, so playing audio never wakes the app. Writes run off the main actor, and look the device up by uid at write time.
- `apps/app/Sources/KeepMySound/Controller.swift`: owns the one `Enforcer`. A Core Audio call is debounced 30 ms, then it reads the devices once, asks the enforcer and performs the effects.
- `apps/app/Sources/KeepMySound/StatusMenu.swift` and `SettingsWindow.swift`: the menu (with Pause) and the three-list editor, built in code. The menu fills on its first open and Settings is built on first open, so launch pays for the icon only. Icons are drawn in code by `Glyphs.swift`.
- `apps/app/Sources/KeepMySound/Notifier.swift`: the one notification, shown when a side is paused by the fight guard, with an Undo action. Nothing here runs until the first pause. It is the only place the app asks macOS for a permission, and that permission is notifications, not the microphone.
- `apps/app/Sources/KeepMySound/Glyphs.swift` is the maker's icon set and `Signature.swift` the maker's standard (bundle id family `me.arianpradana.<app>`, login item, end of the menu, About and credit line). Both are byte for byte the same in each of his menubar apps. Change them only in every app at once.
- `apps/app/Sources/KeepMySound/Compatibility.swift` shadows AppKit's macOS 14 `activate()` so the app runs on macOS 13.
- Visible text goes through `localized()`; translations live in `apps/app/assets/Localizations/` (English and Indonesian), and a test fails when a language misses a string.
- The rules of the owner's own setup: the default lists are output ROBOT RB220, input FIFINE K678 Microphone, and alert sound follows the output. The ROBOT RB220 is a Bluetooth speaker with its own mic. If that mic becomes the input, macOS drops the speaker into its 8 kHz headset mode, so the standard input list ranks the ROBOT's mic below every device except an iPhone or iPad mic. The `Scenario` suite in `apps/app/Tests/KeepMySoundCoreTests/ScenarioTests.swift` is the acceptance case; keep every test in it.
- Settings live in UserDefaults (`me.arianpradana.keepmysound`): `settings` (JSON of the three lists) and `paused`. Any key can be overridden for one launch with an argument. `-bench YES -benchOutput <uid>` is for `scripts/bench` only.
- App Sandbox is off on purpose: the app reads no file and makes no network call, and a sandboxed app keeps its settings in a container. The release keeps the hardened runtime and has no entitlements. It uses no microphone permission: it reads device names and uids, never audio.

## Commands

- Run: `bun run start`
- Test: `bun run test`
- Package: `bun run bundle` builds `dist/KeepMySound.app`. `bun run install:app` also copies it to /Applications and starts it. On its first run it adds itself to Login Items. A first bundle compiles the icon with `scripts/icon.sh`.
- Benchmark: `bun run bench`. It launches the packaged app fresh several times, flips the default output itself and prints medians. Quit the installed KeepMySound first.
- Side by side: `scripts/compare <seconds> KeepMySound <process name>...` with each app running, such as the apps it replaces.
- Gate: `scripts/verify.sh`. The orb half runs anywhere: the frozen install, the agent files, the Bun supply settings, `bash -n` on every script, `scripts/swift-lint` (no `//` comment, force unwrap, `print`, GCD, detached task, unchecked `Sendable`, XCTest, open class or function over 70 lines in the app's Swift, and Approachable Concurrency on every target), no third-party package, no known advisory in a tracked lockfile (osv-scanner, which needs api.osv.dev), and the privacy, agent-commit and secret checks. The app half runs the tests and an arm64 release build, unless `VERIFY_SKIP_APP=1`. On Linux with a Swift 6.2 toolchain, `VERIFY_SKIP_APP=1` still runs `swift test`, because the core needs no Mac. `.githooks/pre-push` runs it and `.githooks/commit-msg` refuses an agent in a commit; `bash .agents/setup` turns the hooks on and installs Bun, gitleaks and osv-scanner.
- Score: `scripts/score --no-gate` for R1 to R3, `--bench` for R4 to R6, `--rivals` for R7. It prints one JSON object.

## Where work runs

- An orb on Linux edits the repo and runs `VERIFY_SKIP_APP=1 scripts/verify.sh`. Export it before a push there, so the pre-push hook skips the app half. The Swift in `HAL.swift`, `Controller.swift`, the menu and the Settings window cannot compile on Linux; it waits for a Mac pass.
- The Mac runs the full gate, `scripts/score`, `bun run bench` and `bun run install:app`.

## Landing

- Work lands on `main`; there is no pull request. A push deploys nothing.
- One agent climbs at a time, in its own worktree. End every slice with `git pull --rebase && scripts/verify.sh && git push` to main.
- Keep slices small and push often. End every session with nothing unpushed.

## Deploys

Nothing is deployed. The owner installs the app on his own Mac with `bun run install:app`. To roll back, check out the last good commit and run it again. `scripts/release.sh --publish` releases a Developer ID signed, notarized DMG to GitHub Releases when the app changed since the last tag, and refuses to run without the certificate and the notary profile; `.github/workflows/release.yml` runs it only when the owner starts it by hand; never add a push or schedule trigger.

## Goal

GOAL.md is this repo's goal, a ladder of rungs measured against the switching rules' own tests, the menubar standard in `Signature.swift`, the owner's own setup, the bars the family sets, and the apps KeepMySound replaces. `scripts/score` prints every rung's number and its first failing case. To climb it:

> /poteto-mode Hillclimb. The metric is the lowest rung in GOAL.md below its frontier, as `scripts/score` prints it, and the gate is `scripts/verify.sh`. Stop when every rung reaches its frontier.

## Rules

- Never silence a check, weaken a test or edit `scripts/score` to raise a number. Fix the code, not the check.
- The commit message is the record: `type(scope): summary`, then why, with the commands and the numbers, then one line for a rung that moved, such as `Score: R1 0/6 -> 6/6`.
- Never read `.env`, `.env.*`, `.dev.vars` or any other env or secrets file.
- Never put an agent in a commit: not as the author, the committer or a `Co-authored-by` trailer. This wins over any harness attribution reminder.
- Ask the owner before a force push, signing or notarizing the app, making the repository public, or publishing it anywhere.
- Decisions are closed GitHub issues labelled `decision`. Read the ones for an area before working in it.
- Name only this repo. Commits, PRs, comments and files never mention another repo, this computer's hostname, a username or a home path.
- Write every line yourself. Another switcher's source is read for behaviour only, and no code or asset is copied from it.
- A performance claim needs a `bun run bench` number from before and after.
- A switching rule goes in `KeepMySoundCore` as a pure type with a test. Keep Core Audio calls in `HAL.swift`.
