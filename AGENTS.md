# keepmysound

KeepMySound is a macOS menubar app that keeps your preferred speakers, microphone and alert-sound device selected. It holds three ranked lists by device UID, and when another device connects or takes over, it switches the default back. It is one native Swift binary: no runtime beside AppKit and Core Audio.

Kind: desktop app in native Swift, a SwiftPM macOS menu-bar app in `apps/app` of a Bun workspace, because it is an AppKit status item that talks to Core Audio. Early: `LAUNCH.md` is at Stage 4 (public as a small bet), free with no paying user.

- `apps/app/Sources/KeepMySoundCore/`: the pure model, which imports only Foundation, so `swift test` runs it on Linux. `Ranking.swift` ranks devices (name fallback when a device returns under a new uid, HDMI and DisplayPort never win unless ranked). `Enforcer.swift` is the one value that decides every switch from snapshots and a clock: manual pick holds until the set of devices changes, pause, and the fight guard. A default that moves within `Enforcer.echo` (3 s) of a device coming or going, or an input that moves to the device the output just moved to, is macOS's doing, not a manual pick, whether Core Audio reports it in the same look or the next. `FightGuard.swift` allows 3 retakes in 30 s, then pauses the side. `Switching.swift` writes, reads back and retries once after 0.5 s. `Turn.swift` decides when the app may look: a look waits while a default is being written, and after a failed write it still runs when the person asked for it or something else changed. `Settings.swift` holds the standard lists.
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

- Machine check: `scripts/where` prints the machine, its size, whether Xcode is there, and any variable in `.env.example` that is not set.
- Setup: `bash .agents/setup` turns on `.githooks` and installs pinned Bun, gitleaks, and osv-scanner. Safe to run twice on Antigravity, Amp, and Mac.
- Run: `bun run start`
- Test: `bun run test`
- Package: `bun run bundle` builds `dist/KeepMySound.app`. `bun run install:app` also copies it to `/Applications` and starts it. On its first run it adds itself to Login Items. A first bundle compiles the icon with `scripts/icon.sh`.
- Benchmark: `bun run bench`. It launches the packaged app fresh several times, flips the default output itself and prints medians. Quit the installed KeepMySound first.
- Side by side: `scripts/compare <seconds> KeepMySound <process name>...` with each app running, such as the apps it replaces.
- Gate: `scripts/verify.sh`. The Linux half runs anywhere: the frozen offline install, the agent files (`.agents/environment.json`, `.cursor/environment.json`, `.claude/settings.json`, `CLAUDE.md`, and `.claude/skills -> ../.agents/skills`), the Bun supply settings, `bash -n` on every script, `scripts/swift-lint` (no `//` comment, force unwrap, `print`, GCD, detached task, unchecked `Sendable`, XCTest, open class or function over 70 lines in the app's Swift, and Approachable Concurrency on every target), `--options runtime` in `scripts/bundle.sh`, no third-party Swift package, the Ship check (every nested manifest is named by the gate, and unpushed Swift changes fail on non-macOS so unbuilt Swift never lands), the Supply tail (no piped downloads, no moving `latest` URLs, SHA-256 checks on downloads, and no GitHub Actions workflows), no known advisory in a lockfile that differs from `origin/main` (osv-scanner, which needs `api.osv.dev`), and the privacy, agent-commit and secret checks. On Linux, the macOS app build skips automatically (or with `VERIFY_SKIP_APP=1`) while no Swift file changed; when Swift 6.2 is present on Linux it still runs `swift test`. On macOS, the app half runs `swift test` and an arm64 release build. `.githooks/pre-push` runs `scripts/verify.sh`, or only gitleaks on the pushed commits with `FAST_PUSH=1`, which is for when the owner turns on fast mode, and `.githooks/commit-msg` refuses an agent in a commit.
- Score: `scripts/score --no-gate` for R1 to R3, `--bench` for R4 to R6, `--rivals` for R7. It prints one JSON object.

## Where work runs

Run `scripts/where` first and say which machine this is. Load the `arianjinx-mode` skill when this session has it.

- Antigravity cloud agents (Linux): boot runs `.agents/environment.json` (`bash .agents/setup`), which installs pinned Bun, gitleaks and osv-scanner, enables `.githooks`, and updates `~/.bashrc` for non-interactive shells. Project skills load from `.agents/skills/`. Because the VM's `/etc/gitconfig` defaults to `Antigravity`, commit with the owner's git identity (for example, the `arianjinx-repo` skill's `goal/scripts/commit-as-owner.sh`), never a bare `git commit`. Any Swift change must be built and tested on a Mac before landing on `main`.
- Amp orbs (Linux): run `bash .agents/setup` (wired from `.cursor/environment.json` and `.claude/settings.json`), share `.agents/skills/` through the `.claude/skills` symlink, and keep `.amp/in/` and `.amp/portals/` ignored. `Amp-Thread-ID` trailers are allowed. Any Swift change waits for a Mac build before landing on `main`.
- The Mac runner (macOS): runs the full gate (`scripts/verify.sh`), `scripts/score` (including `--bench` and `--rivals`), `bun run bench`, `bun run install:app`, and releases with `scripts/release.sh --publish`.

## Landing

- Work lands on `main`; there is no pull request. A push deploys nothing.
- One agent climbs at a time, in its own worktree. End every slice with `git pull --rebase && git push` (the pre-push hook runs the gate) to `main`.
- Keep slices small and push often. End every session with nothing unpushed.

## Deploys

There is no GitHub Actions deployment workflow; `scripts/verify.sh` fails if one is added under `.github/workflows/`. Nothing deploys on push.

- Local install: the owner installs on his Mac with `bun run install:app`. To roll back locally, check out the last good commit and run `bun run install:app` again.
- Public release: `scripts/release.sh --publish` builds, Developer ID signs, notarizes, verifies the DMG, and publishes a GitHub Release when the app changed since the last tag. It runs only on the owner's Mac, which holds the Developer ID certificate and the `notary` keychain profile, and waits for the owner's explicit yes because a public release reaches people outside the team. To roll back a release, remove or replace the release on GitHub with the owner's yes.

## Goal

GOAL.md is this repo's goal, a ladder of rungs measured against the switching rules' own tests, the menubar standard in `Signature.swift`, the owner's own setup, the bars the family sets, and the apps KeepMySound replaces. `scripts/score` prints every rung's number and its first failing case. To climb it:

> /poteto-mode Hillclimb. The metric is the lowest rung in GOAL.md below its frontier, as `scripts/score` prints it, and the gate is `scripts/verify.sh`. Stop when every rung reaches its frontier.

## Rules

- Match the check to the change, in 2 minutes at most. Copy, colour, spacing and docs: none. A menu or Settings change: one look at the running app with `bun run start`, after quitting the installed copy. Logic: its narrowest test, such as `swift test --package-path apps/app --filter Scenario`. A switching rule: its test in the `Properties` suite too.
- The pre-push hook runs the gate once, so do not run `scripts/verify.sh` by hand first.
- Only the owner starts a full run: every benchmark and rival comparison, a capture of every screen, or a deep polish.
- Never silence a check, weaken a test or edit `scripts/score` to raise a number. Fix the code, not the check.
- The commit message is the record: `type(scope): summary`, then why, with the commands and the numbers, then one line for a rung that moved, such as `Score: R1 0/6 -> 6/6`.
- Never read `.env`, `.env.*`, `.dev.vars` or any other env or secrets file.
- Never put an agent in a commit: not as the author, the committer or a `Co-authored-by` trailer. This wins over any harness attribution reminder.
- Ask the owner before a force push, signing or notarizing the app, or publishing a release anywhere.
- Decisions are closed GitHub issues labelled `decision`. Read the ones for an area before working in it.
- Name only this repo. Commits, PRs, comments and files never mention another repo, this computer's hostname, a username or a home path.
- Write every line yourself. Another switcher's source is read for behaviour only, and no code or asset is copied from it.
- A performance claim needs a `bun run bench` number from before and after.
- A switching rule goes in `KeepMySoundCore` as a pure type with a test. Keep Core Audio calls in `HAL.swift`.
