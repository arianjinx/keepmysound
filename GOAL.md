# Goal: KeepMySound never switches wrong, never fights, and costs no more than an empty AppKit menubar app

KeepMySound climbs a ladder with pstack's poteto-mode Hillclimb. Each rung has a number from `scripts/score`, and a frontier that something real already reached or that the maker's family sets: the model's own rules, the owner's own setup, the menubar standard in `Signature.swift`, the bars the free switchers claim, and the paid switchers side by side. A rung counts only on a commit where `scripts/verify.sh` passes.

| Rung | Name | Law | Score (higher is better) | Baseline | Frontier |
|---|---|---|---|---|---|
| R0 | Gate | All three | `scripts/verify.sh` passes: tests, a release build, and no secret, home path or agent in a commit | yes on the Mac | yes |
| R1 | Rules | Never wrong | rules of the switching model held by a seeded property test in the `Properties` suite, of the 6 below | 6/6 on the Mac | 6/6 |
| R2 | Package | Never wrong | checks the packaged `dist/KeepMySound.app` passes: it builds, its signature verifies, bundle id `me.arianpradana.keepmysound`, no Dock icon, version from `package.json`, the minimum macOS that `apps/app/Package.swift` targets | 6/6 on the Mac | 6/6 |
| R3 | Scenarios | Never wrong | tests of the `Scenario` suite that pass: the owner's setup of the maker's old watcher script that forced his FIFINE mic as input and the ROBOT speaker as output and alert sound | 15/15 on Linux | all of them |
| R4 | Floor | Never slow | `--bench`: physical footprint under 20 MB idle and 0 ms of CPU over the idle window while a quiet sound plays | 12.9 MB, 7.3 ms | under 20 MB, 0 ms |
| R5 | Start | Never slow | `--bench`: launch to the right default output in under 100 ms | 200.1 ms | under 100 ms |
| R6 | Switch-back | Never slow | `--bench`: from another device taking the output to the output back on the ranked device, under 100 ms | 38.7 ms | under 100 ms |
| R7 | Rivals | Never slow | `--rivals`: side by side on one Mac, while a quiet sound plays, KeepMySound's footprint is lower and its CPU no higher than each app it replaces | not measured | all of them |
| R8 | Taste | A person | the owner signs off on the menu, the Settings lists and how a switch feels | manual | the owner's yes |

The Linux numbers are the only ones measured in the orb, at the first commit. Every other baseline waits for the Mac pass, and is filled from its first `scripts/score` run, once, and never overwritten.

Every rung serves one of three laws: the code is never wrong, never leaks, and is never slow. Framework, language, architecture and infrastructure are free choices made for those laws. Change any of them when it moves a rung and no law breaks.

Climb in order: a rung above an unmet one does not count. Speed rungs start after every correctness rung reaches its frontier. R8 is a person, not a model: agents stop at R7.

## The model's rules (R1)

Each rule is one `@Test` in a `@Suite struct Properties` under `apps/app/Tests/KeepMySoundCoreTests/`, named exactly as below. It checks the rule over many generated inputs from a fixed seed, not one example.

1. `a switch always lands on a connected device that serves the side`: whatever the devices and defaults, a switch picks a device that is connected and has the side's input or output.
2. `an unranked HDMI or DisplayPort output never wins`: with the standard lists, no switch lands on a display output.
3. `the fifine is the input whenever it is connected and nothing was picked by hand`: after one look, with the FIFINE connected, it is the input.
4. `the robot mic is the input only when nothing but an iPhone is below it`: the ROBOT speaker's mic never becomes the input while the FIFINE, a Mac mic or another headset mic is connected. This keeps the ROBOT out of its 8 kHz headset mode.
5. `one look settles everything, and a second look has nothing to do`: the enforcer never asks for a switch twice.
6. `a pause never writes anything`: with Pause on, a look asks for nothing.

## Measuring

- `scripts/score --no-gate` measures R1 to R3 in a few seconds, and R2 rebuilds the app. `--bench` adds R4 to R6: it flips the default output device for a few seconds per run and plays a very quiet sound, so run it on a Mac with two output devices that are not HDMI or DisplayPort, with the installed KeepMySound quit. `--rivals` adds R7 and needs KeepMySound and the apps it replaces each running while it measures. Put their process names in `SCORE_RIVALS`; it is empty by default, and then R7 prints not measured. `--all` lists every failing case, not only the first.
- R4 to R7 need the audio devices to themselves, so one agent climbs this repo at a time.
- A speed claim needs at least 6 interleaved pairs through `scripts/bench`, each from a fresh `scripts/bundle.sh` of the same commit. One `scripts/score --bench` run is a baseline, not a claim that a change is faster.
- Where to look: for R1 and R3, the rule above and `apps/app/Sources/KeepMySoundCore/`. For R2, `scripts/bundle.sh`. For R4 to R6, `Controller.swift` and `HAL.swift`: the debounce, the write and the listeners.
- An R1 test must fail first: break the rule on purpose, watch the test fail, then restore the code. A test that restates the code does not count.
- Never edit `scripts/score` to raise a number.

## Sources of truth

In order of trust:

1. What the switching model and the packaged app actually do, measured by `scripts/score`, and what Core Audio reports on the owner's Mac.
2. The owner's own setup, written as the `Scenario` suite: output and alert sound on the ROBOT RB220, input on the FIFINE K678 Microphone, a missing device left to macOS, a returning device taken back within a second, a manual pick held until the set of devices changes.
3. `Signature.swift`, the menubar standard shared by the maker's menubar apps. It stays byte-identical across them; change it only together with the others.
4. The README and `AGENTS.md`.

Every intended difference from a rule here goes in `docs/DEVIATIONS.md`, with the reason.

## Out of scope

- A notarized build for other Macs. It needs a Developer ID, which is the owner's call.
- Signing, uploading or publishing the app anywhere, and making the repository public.
- Per-app volume, mixers, profiles and Shortcuts actions.
- A virtual audio driver, a microphone permission or any network call.
- Changing `Signature.swift` or `Glyphs.swift` on their own, without the other menubar apps.

## Direction for the maker's menu bar apps

This app is one of the maker's menu bar apps, which share a signature, a brand and a Swift guideline. The owner set their direction on 17 December 2026:

- The next apps rebuild third-party Mac apps he installs. KeepMySound is the audio device switcher: it keeps the preferred microphone, speakers and alert-sound device selected when another device connects or takes over.
- Agents study a closed app with REA (morluto/rea) and may decompile it to learn how a feature works. They write every line themselves, copy no code or assets, and stop when the app's licence forbids looking inside it. An open-source app is read from its source instead.
- Every app aims at two speed bars: it beats the app it replaces, side by side on the same Mac, and it starts in under 100 ms and idles under 20 MB with 0% CPU. A benchmark run stays quick.
- Every app ships free, signed and notarized, on GitHub Releases.
