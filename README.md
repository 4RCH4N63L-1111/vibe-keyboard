# vibe-keyboard

Set up the four-key "vibe coding" mini keyboard on [Omarchy](https://omarchy.org/),
so you can talk to Claude Code and answer its prompts without touching your main keyboard.

![The vibe coding mini keyboard: four keys labelled Yes always, No, Yes and MIC, with an RGB light strip and a USB-C cable](docs/keyboard.jpg)

| Key            | What it sends out of the box | What it does after setup |
|----------------|------------------------------|--------------------------|
| **MIC**        | Ctrl+Shift+V                 | Hold to talk, let go to type what you said |
| **Yes**        | Enter                        | Enter (unchanged) |
| **No**         | Backspace                    | Escape, which declines a Claude Code prompt |
| **Yes always** | Ctrl+Enter                   | `2` in a terminal ("Yes, and don't ask again" in Claude Code), Ctrl+Enter anywhere else |

The keyboard has its own microphone (the small hole next to MIC), and the script makes dictation use it.

The new shortcuts apply only to the mini keyboard. Ctrl+Shift+V, Backspace and Ctrl+Enter on your main keyboard keep working as before.

## Is this my keyboard?

This keyboard comes in two versions:

- **Wireless**, which comes with a small USB wireless dongle. You plug the dongle into your computer.
- **Wired**, which has no dongle and plugs straight in with its USB-C cable.

> **This script has only been tested with the wireless version that comes with the USB dongle.** The wired version may show up with a different USB ID or device name. If it does, the script won't find it.

These keyboards are sold under several brand names. The script looks for the chip inside the dongle, not for a brand. Plug in the dongle (or your wired keyboard) and run:

```bash
grep -A1 'Vendor=4c4a Product=4155' /proc/bus/input/devices
```

If it's the right keyboard you'll see:

```
I: Bus=0003 Vendor=4c4a Product=4155 Version=0100
N: Name="Jieli Technology USB Composite Device Keyboard"
```

What else identifies it:

| What                     | Value |
|--------------------------|-------|
| USB ID                   | `4c4a:4155` |
| Input device name        | `Jieli Technology USB Composite Device Keyboard` (and a matching `... Mouse`) |
| Hyprland device name     | `jieli-technology-usb-composite-device-keyboard` (from `hyprctl devices`) |
| Microphone (PipeWire)    | `alsa_input.usb-Jieli_Technology_USB_Composite_Device_<serial>-00.mono-fallback`, shown as "USB Composite Device" |

These values come from the wireless version's dongle. If your USB ID is different, this script won't find your keyboard.

## Install

Run these as your normal user, from a terminal on the Omarchy desktop (not over SSH, and not with `sudo`):

```bash
git clone https://github.com/4RCH4N63L-1111/vibe-keyboard.git
cd vibe-keyboard
bash install.sh
```

If the keyboard isn't plugged in yet, the script waits up to a minute for it. Then it:

1. finds the keyboard,
2. sets up dictation if you don't have it yet (it may ask for your password),
3. makes dictation use the keyboard's microphone,
4. adds the key shortcuts.

Then click into a text box, hold **MIC**, say something and let go. Your words appear as text, and **Yes** sends them.

> On Omarchy 4.5 and later, dictation uses Superwhisper. Its default Cloud mode sends your speech over the internet. To see or change the mode, run `superwhisper settings`.

## Uninstall

Run the script again:

```bash
bash install.sh
```

The second run removes everything it added and puts back your earlier dictation app, microphone and shortcuts. If it installed Superwhisper or Voxtype, it asks whether to remove that too. A third run sets the keyboard up again.

`bash install.sh --uninstall` only ever removes, so it's safe to run more than once.

## Omarchy versions

The script needs **Omarchy 4 or later**. On Omarchy 2 or 3 it stops without changing anything, so upgrade to Omarchy 4 first.

| Omarchy       | Dictation |
|---------------|-----------|
| 4.5 and later | `omarchy-dictation`. Superwhisper is used, and installed if needed. If you use another app (Voxtype, Hex), you're asked whether to switch |
| 4.0.x         | Voxtype, installed if needed |

The shortcuts live in `~/.config/hypr/mini-keyboard.lua`, which is loaded by one `require("hypr.mini-keyboard")` line at the end of `~/.config/hypr/bindings.lua`. Each shortcut is limited to the mini keyboard with Hyprland's per-device binds, which arrived in Hyprland 0.55, the version Omarchy 4 started with.

## Troubleshooting

- **MIC doesn't type anything.** Check that dictation works on its own first: Omarchy 4.5 and later use Alt+Space, and older versions use F9 or Super+Ctrl+X. If it does, check that the keyboard's microphone is the one selected: run `superwhisper settings`, or look at `device` under `[audio]` in `~/.config/voxtype/config.toml`.
- **"its microphone did not appear".** Unplug the keyboard, plug it back in, and run the script twice.
- **"this machine already has mini keyboard shortcuts".** Someone added shortcuts for this keyboard to `~/.config/hypr/bindings.lua` by hand. Remove them, then run the script.
- **Hyprland shows a config error after setup.** That shouldn't happen: the script checks `hyprctl configerrors` and undoes everything if its change caused one. If it does happen, run `bash install.sh --uninstall`.

## License

MIT
