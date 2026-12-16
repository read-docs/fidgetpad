# fidgetpad plan

A free, open-source menu-bar fidget toy for Macs with a Force Touch trackpad.
You play with it on the trackpad and it answers through the trackpad's haptic engine.

## Shape of the app

- Swift Package, one executable target (`FidgetPad`), macOS 14+. No Xcode project:
  `build.sh` runs `swift build -c release` and assembles `FidgetPad.app`
  (Info.plist with `LSUIElement`, icon, ad-hoc signature).
- AppKit app with no Dock icon. An `NSStatusItem` menu opens the toy panel, settings,
  a haptic test bench and quit.
- The toy lives in a small floating `NSPanel` (`.nonactivatingPanel`), so summoning it
  does not steal focus from the app you were using. A global shortcut (Carbon
  `RegisterEventHotKey`, needs no Accessibility permission) toggles it. Default: ⌃⌥F.
- Settings window (SwiftUI): haptic strength, sound on/off, launch at login
  (`SMAppService.mainApp`), shortcut recorder.

```
Sources/FidgetPad/
  main.swift              entry point, CLI debug modes (--haptics, --touches)
  App/                    AppDelegate, status item, panel, settings window, hotkey
  Multitouch/             dlopen bridge to MultitouchSupport, touch stream
  Haptics/                Haptics protocol, private-API engine, system fallback
  Audio/                  synthesized click/pop sounds (AVAudioEngine)
  Toys/                   Toy protocol + the toys, all drawn with Core Graphics
```

## Toys

1. **Flywheel**: a notched wheel with inertia. Circle one finger anywhere on the
   trackpad (or drag around it with the cursor) to spin it. Each notch that passes
   the pointer is a haptic tick, so slow turns feel like a ratchet and fast spins
   blur into a purr. Friction slowly brings it to rest.
2. **Pop sheet**: a grid of bubbles. Moving the cursor over a bubble gives a faint
   rim bump; clicking pops it with a sharp haptic and a pop sound. When the sheet is
   empty it refills.
3. **Grain**: a texture plate. The whole trackpad maps onto the plate; slide a finger
   and you feel its surface. Materials: ridges (evenly spaced), gravel (random
   grains), and corduroy (dense fine lines). Bump strength follows finger speed.

Plus a **Haptic lab** view (debug): one cell per actuation ID; hovering a cell fires
it, so you can compare them with a finger resting on the pad.

## Haptics

`protocol Haptics { func play(_ event: HapticEvent, intensity: Float) }`

- `MTHaptics` (preferred): `MultitouchSupport.framework` loaded at runtime with
  `dlopen`/`dlsym`. `MTDeviceCreateList` → built-in device → `MTDeviceGetDeviceID` →
  `MTActuatorCreateFromDeviceID` → `MTActuatorOpen` → `MTActuatorActuate(act, id, 0, f1, f2)`.
  Calls run on a serial queue and are rate limited.
- `SystemHaptics` (fallback): `NSHapticFeedbackManager.defaultPerformer`, used when any
  symbol or the actuator is missing.
- Haptics only fire while a finger touches the trackpad. Every toy is touch-driven,
  so that holds during play.
- Semantic events (`tick`, `bump`, `pop`, `thud`, `buzz`) map to actuation IDs in one
  table, so tuning after hands-on testing is a one-line change.

## Raw touches

`MTRegisterContactFrameCallback(device, cb)` + `MTDeviceStart(device, 0)`. The cursor
and system gestures keep working. The stream runs only while the panel is visible.

Contact record (96 bytes, layout from OpenMultitouchSupport / M5MultitouchSupport,
read by byte offset so a mismatch cannot corrupt memory):

| offset | type | field |
| --- | --- | --- |
| 0 | Int32 | frame |
| 8 | Double | timestamp |
| 16 | Int32 | path index (finger slot) |
| 20 | Int32 | state (1 start … 4 touching … 7 leaving) |
| 24 | Int32 | finger id |
| 32 | 2×Float | normalized position (0…1, origin bottom-left) |
| 40 | 2×Float | normalized velocity |
| 48 | Float | total capacitance ("size") |
| 56 | Float | angle |
| 60 / 64 | Float | major / minor axis |
| 68 | 2×Float | absolute position (mm) |
| 76 | 2×Float | absolute velocity |
| 92 | Float | density |

`FidgetPad --touches` prints live contacts so the layout can be checked by hand.

## Why private APIs are fine here

fidgetpad is distributed outside the App Store, so it may load private frameworks.
The cost: Apple can change or remove them in any macOS update. Every private call is
looked up at runtime and the app falls back to public APIs (`NSHapticFeedbackManager`
for haptics, cursor events for input) when a symbol is missing.

## Distribution

No paid Developer ID, so no notarization. Release builds are ad-hoc signed; users
remove the quarantine flag with `xattr -dr com.apple.quarantine FidgetPad.app`, or
build from source.

## Revision 2: cursor lock, flat look, more widgets

- While the panel is open, the app activates and the cursor is hidden and frozen
  over the panel (`CGAssociateMouseAndMouseCursorPosition(0)`). Raw touches map 1:1
  from the trackpad onto the toy. Esc, ⌘-Tab or closing frees the cursor. Clicks
  still land on the panel, and their Force Touch stage and pressure become
  "press force".
- Every toy lives in a fixed 420×250 virtual space, the trackpad's aspect ratio.
- Look: flat shapes, one surface tone, one accent colour, no title bar.
  Toys are switched with the keyboard or the menu.
- New toys: Slider, Switches, Marble. Pop sheet pops at a configurable force,
  by default a deep press.

## Revision 3: eight more toys

Clicker, Safe dial, Zipper, Rubber band, Magnets, Newton's cradle, Joystick and
Zen rake. They come from classic fidget categories, filtered for what the trackpad
can sense (finger positions, multi-touch, click force) and feel (short pulses
while a finger is down). Plumbing added for them:
- `Finger.size`
- a `.detent` haptic event (waveform 2, "strong click") for "different" notches
- a shared `CircleDrive` helper used by Flywheel and the Safe dial
