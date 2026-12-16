<img src="assets/icon.png" width="96" height="96" alt="">

# fidgetpad

A free, open-source fidget toy for the Mac menu bar. You play with it on the
trackpad, and it pushes back through the Force Touch haptic engine, so you
feel notches, pops and textures under your finger.

## Toys

| Toy | How to play it |
| --- | --- |
| **Flywheel** | Circle one finger anywhere to spin a notched wheel. Rest the finger to brake. |
| **Clicker** | A pen clicker. Pressure builds in light ticks, then it snaps down and latches. Press again to release it. |
| **Pop sheet** | Slide onto a bubble and press hard to pop it (by default a Force Touch deep press). |
| **Safe dial** | Circle to turn a 40-number dial. Find the hidden combination by feel (right, left, right): the right number clicks differently. |
| **Rubber band** | Stretch a band between two fingers. It creaks faster as it stretches, snaps when you lift one finger, and breaks if you overdo it. |
| **Grain** | Slide to feel ridges, gravel, a waffle grid or fine silk. Click to change material. |
| **Zipper** | Grab the pull and drag. You feel every tooth, and a fast pull purrs. |
| **Slider** | 12 steps, with a click at each step and a thud at the ends. |
| **Switches** | Five toggles. Slide to pick one and click to flip it. |
| **Magnets** | Drag a puck. One magnet tugs it in and snaps it on; the other pushes back like a soft wall. |
| **Newton's cradle** | Grab any ball and pull: it brings every ball between it and that end, so you can swing one to four. Rest a finger on the pad to feel the clacks. |
| **Joystick** | Touch anywhere and push: an eight-sided gate, a centre detent, and a button on click. |
| **Marble** | Hold a finger off-centre to tilt the box. |
| **Zen rake** | Draw grooves in sand, then feel the ones you drew. Deep press to smooth it. |
| **Haptic lab** | In the menu: every actuation ID on a grid. |

Press **⌃⌥F** (you can change it) or use the menu-bar icon to open the toy.
While it's open, the cursor is hidden and frozen, so the whole trackpad
becomes the toy surface.

| Key | Action |
| --- | --- |
| ← → or 1–9 | switch toy |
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

1. Download `FidgetPad-x.y.z.dmg` from the
   [Releases page](https://github.com/read-docs/fidgetpad/releases/latest) and open it.
2. Drag `FidgetPad.app` onto the `Applications` folder. (A `.zip` is there too, if you prefer.)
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
git clone https://github.com/read-docs/fidgetpad.git
cd fidgetpad
./build.sh          # → build/FidgetPad.app (universal, ad-hoc signed)
./build.sh --run    # build and launch
./build.sh --zip    # also produce build/FidgetPad-<version>.zip
./build.sh --dmg    # also produce build/FidgetPad-<version>.dmg
```

## Settings

From the menu-bar icon, choose **Settings…** (⌘,). There are four tabs:

- **General**: the toggle shortcut, which toy to start with (the last one
  played or a fixed one), launch at login, window size (Small, Medium, Large,
  Huge), where the window opens (where you left it, the centre of the screen,
  or below the menu-bar icon), and the cursor lock.
- **Appearance**: a theme (Match system, Graphite, Midnight, Paper, Sand) and an
  accent colour. Pick a preset swatch or any colour you like, or keep the
  theme's own.
- **Toys**: a grid of every toy. Click one to hide or show it, drag to reorder.
  Hidden toys are skipped by ← → and 1–9.
- **Haptics & Sound**: overall haptic strength, the pop sheet's pop force, a
  strength for each toy, and sound on/off and volume. Sounds are synthesized, with no bundled
  audio.

## Releasing

Push a version tag and GitHub Actions builds the universal app and publishes a
release with the `.dmg` and `.zip` attached:

```sh
git tag v0.2.1 && git push origin v0.2.1
```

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
