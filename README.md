<img src="assets/icon.png" width="96" height="96" alt="">

# fidgetpad

A free, open-source fidget toy for the Mac menu bar. You play with it on the
trackpad, and it pushes back through the Force Touch haptic engine, so you
feel notches, pops and textures under your finger.

## Toys

- **Flywheel**: a notched wheel with momentum. Circle one finger anywhere on
  the trackpad to spin it. Each notch is a tick. Rest your finger to brake.
- **Pop sheet**: a sheet of bubbles. Slide onto one to feel its edge, then
  press hard to pop it. The bubble squishes as you push, and the default
  needs a Force Touch deep press. You can change the force in Settings.
- **Grain**: slide a finger to feel ridges, gravel, a waffle grid or fine
  silk. Click to change the material.
- **Slider**: a 12-step slider with a click at every step and a thud at each
  end.
- **Switches**: a row of toggles. Slide to pick one and click to flip it.
- **Marble**: hold a finger off-centre to tilt the box and feel the marble
  knock into walls and pegs.
- **Haptic lab** (in the menu): every actuation ID on a grid.

Press **⌃⌥F** (you can change it) or use the menu-bar icon to open the toy.
While it's open, the cursor is hidden and frozen, so the whole trackpad
becomes the toy surface.

| Key | Action |
| --- | --- |
| ← → or 1–6 | switch toy |
| Esc | free the cursor (press again to close) |
| click the toy | lock the cursor again |
| ⌃⌥F | close |

Switching apps with ⌘-Tab also frees the cursor. To turn the cursor lock off
completely, use Settings.

## Requirements

- macOS 14 Sonoma or later. Apple Silicon or Intel.
- A Force Touch trackpad: any MacBook from 2015 on, or a Magic Trackpad 2 or
  later. Without one the toys still work, but you won't feel anything.
- Haptics only play while a finger touches the trackpad. That's how the
  hardware works, and fidgetpad is played by touch anyway.

## Install

### Download

1. Download `FidgetPad-x.y.z.zip` from the Releases page and unzip it.
2. Move `FidgetPad.app` to `/Applications`.
3. fidgetpad isn't notarized, because that needs a paid Apple Developer
   account. macOS will therefore say it "can't be opened" or "is damaged".
   Clear the quarantine flag once:

   ```sh
   xattr -dr com.apple.quarantine /Applications/FidgetPad.app
   ```

   Or open it, go to **System Settings → Privacy & Security**, and click
   **Open Anyway**.

### Build from source

You need the Swift toolchain. Full Xcode or just the Command Line Tools
(`xcode-select --install`) both work.

```sh
git clone <this repo>
cd fidgetpad
./build.sh          # → build/FidgetPad.app (universal, ad-hoc signed)
./build.sh --run    # build and launch
./build.sh --zip    # also produce build/FidgetPad-<version>.zip
```

## Settings

From the menu-bar icon, choose **Settings…**:

- haptic strength (off to strong)
- pop force (from a plain click to a deep Force Touch press)
- whether to hide and lock the cursor while playing
- sounds on or off, and volume (sounds are synthesized, with no bundled audio)
- launch at login
- toggle shortcut

## How it works, and the private-API caveat

The public haptics API (`NSHapticFeedbackManager`) offers three faint
patterns. To get crisp clicks, taps and thuds, and to read where your fingers
are on the trackpad, fidgetpad uses Apple's **private**
`MultitouchSupport.framework`:

- `MTActuatorCreateFromDeviceID` / `MTActuatorActuate` fire haptic waveforms
  directly.
- `MTRegisterContactFrameCallback` streams raw per-finger positions, but only
  while the toy panel is open. The cursor and system gestures keep working
  while it runs.

That's why fidgetpad can't be in the Mac App Store, and why a future macOS
update could break it. Every private symbol is looked up at runtime. If one is
missing, fidgetpad falls back to `NSHapticFeedbackManager` for haptics and to
cursor movement for input, so it degrades instead of crashing. No special
permissions are needed: no Accessibility access, no Input Monitoring.

Two debug modes help when something feels off:

```sh
build/FidgetPad.app/Contents/MacOS/FidgetPad --haptics          # fires IDs 1–6, 15, 16 one by one
build/FidgetPad.app/Contents/MacOS/FidgetPad --haptics 2 6 16   # just these
build/FidgetPad.app/Contents/MacOS/FidgetPad --touches          # prints raw finger data
```

See [docs/PLAN.md](docs/PLAN.md) for the architecture and the reverse-engineered
data layouts.

## Credits

Notes on the private API come from the open-source projects
[mactic](https://github.com/MatMercer/mactic),
[HapticKey](https://github.com/niw/HapticKey) and
[OpenMultitouchSupport](https://github.com/Kyome22/OpenMultitouchSupport).
fidgetpad doesn't include their code.

## License

[MIT](LICENSE)
