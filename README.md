<p><img src="docs/icon.png" width="96" height="96" alt="KeepMySound icon"></p>

# KeepMySound

macOS menu bar app that keeps your preferred speakers, microphone and alert sound selected. One native Swift binary.

macOS has no priority list for audio devices. When AirPods connect, a monitor wakes, or an iPhone offers its mic, macOS often moves your sound to that device. KeepMySound keeps three ranked lists: where sound plays, where it is recorded, and where alert sounds play. When a default changes, it switches back to the best device on your list.

## Install

1. Download `KeepMySound-<version>.dmg` from the [latest release](https://github.com/arianjinx/keepmysound/releases/latest).
2. Open the DMG and drag KeepMySound onto the Applications folder.
3. Open KeepMySound from Applications. Its speaker icon appears in the menu bar.
4. Open Settings from its menu and rank your devices.

KeepMySound needs macOS 13 or later on a Mac with Apple silicon. Each release is signed and notarized by Apple, so it opens with no warning. On its first run it adds itself to System Settings › General › Login Items & Extensions (Login Items on macOS 13 and 14), so it starts each time you log in. Turn that off with Start at Login in its menu.

## Use

Rank your devices in Settings, from the menu bar icon. Each list is saved by device UID, so two devices with the same name stay apart. When a device comes back under a new UID, KeepMySound finds it by name and keeps its place.

Out of the box, the lists are set for the maker's own desk:

| Side | First | Then |
| --- | --- | --- |
| Output | ROBOT RB220 | any other device, except HDMI and DisplayPort |
| Input | FIFINE K678 Microphone | any other device, then the ROBOT RB220's mic, then an iPhone or iPad mic |
| Alert sound | follows the output | |

The ROBOT RB220 is a Bluetooth speaker with its own mic. If that mic becomes the input, macOS drops the speaker into a low-quality 8 kHz headset mode. So its mic ranks below every other microphone.

How it behaves:

- **A missing device is left alone.** If your first choice is not connected, KeepMySound leaves whatever macOS picked. When the device comes back, it selects it again within about a second.
- **A manual pick holds.** If you pick a device yourself in System Settings, KeepMySound leaves it until a device connects or disconnects. Then it applies your lists again. A change macOS makes in the first 3 seconds after a device connects or disconnects is not your pick, so it is switched back.
- **Pause is one click.** Choose Pause KeepMySound in the menu to stop all switching. Choose it again to resume. Apply Now lifts a hold and applies your lists.
- **It stops fights.** If a device takes a default back 3 times in 30 seconds, KeepMySound pauses that side and shows one notification with Undo.
- **HDMI and DisplayPort outputs never win** unless you rank them yourself. A monitor with no speakers still shows up as an audio device, and it comes back on every wake.

KeepMySound is in English and Indonesian.

## Permissions

| Permission | When it asks | Why |
| --- | --- | --- |
| Notifications | The first time it pauses a side | To show one notification with Undo. It works without this permission. |

KeepMySound asks for no microphone permission. It reads device names and UIDs, never audio. It installs no audio driver and makes no network connections.

## Uninstall

1. Open the KeepMySound menu and turn off Start at Login.
2. Choose Quit KeepMySound from the same menu.
3. Drag KeepMySound from Applications to the Trash.
4. To remove its settings too, run:

   ```sh
   defaults delete me.arianpradana.keepmysound
   ```

## Build from source

You need a Mac with Apple silicon, Xcode with Swift 6.2 or later, and [Bun](https://bun.sh).

```sh
bash .agents/setup
bun run install:app
```

`bun run install:app` builds `dist/KeepMySound.app`, copies it to Applications and opens it. It needs a Developer ID or Apple Development certificate. Without one, run `scripts/bundle.sh` and open the app in `dist/`. `scripts/release.sh` builds the DMG for a release. [AGENTS.md](AGENTS.md) lists every command and how the code is laid out, [GOAL.md](GOAL.md) holds the goals the project measures itself against, and [docs/DEVIATIONS.md](docs/DEVIATIONS.md) says where KeepMySound departs from them.

## Contributing

This is a personal project. Open an issue before you send a pull request.

## License

[MIT](LICENSE), © 2026 Arian Pradana.

Made by [arianjinx](https://arianpradana.me).
