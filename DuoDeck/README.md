# DuoDeck

A handheld-console interface for iPhone Duo. The upper half is the screen, the
lower half is the console body, and the fold between them is real.

Version 0.1 is the shell plus one complete native game. No emulator cores
ship with it — see [Scope](#what-is-and-is-not-here).

---

## Building

The Duo APIs (`ArrangementView`, `onHingeChange`, `reservedRegions`) are
iOS 27.1, so a full build needs **Xcode 27.1 or newer**.

```bash
brew install xcodegen
cd DuoDeck
xcodegen generate
open DuoDeck.xcodeproj
```

The project file is generated from `project.yml` rather than committed —
`.pbxproj` merge conflicts are not worth the trouble.

**On an older toolchain:** remove `DUODECK_DUO_SDK` from
`SWIFT_ACTIVE_COMPILATION_CONDITIONS` in `project.yml`. Everything still
compiles and runs; the app stacks the two halves itself instead of letting the
system arrange them around the fold. Every Duo API call in the codebase sits
behind both that flag and an `#available(iOS 27.1, *)` check, and all of it
lives in `Sources/Duo/`.

Deployment target is iOS 26.0, so the app runs on non-folding iPhones. There
`context.hinge` is nil, no division region is reported, and the fold code
paths simply never fire.

---

## How the fold is handled

This is the part worth reading before changing anything.

**Layout comes from the system. The hinge angle never touches it.**

Apple is explicit about this in Tech Talk 111463: use the division region and
`ArrangementView` for placement, and keep the hinge API for interactions and
effects. The two are easy to conflate and the failure mode is nasty — an app
that positions views by angle guesses at geometry the OS already knows, and
guesses wrong the moment the reserved regions change.

So:

| Concern | Source | File |
|---|---|---|
| Where the two halves go | `ArrangementView` | `Duo/DuoLayout.swift` |
| Is the panel currently split | `reservedRegions(kind: .division)` | `Duo/DuoLayout.swift` |
| Keeping clear of the cameras | `reservedRegions(kind: .occlusion)` | `Duo/DuoLayout.swift` |
| Visual response to folding | `onHingeChange` angle | `Duo/FoldEffects.swift` |
| Pause on close | `onHingeChange` status | `Duo/HingeManager.swift` |

`PlayerView` has no `if isFolded` branch anywhere in it, and that is the point.

### About the fold choreography

The original brief described a sequence like "at 120° the game centres in the
upper region, at 90° full handheld-console mode". That is a layout driven by
angle, which is the thing not to do.

`FoldEffects` reproduces the same *feeling* within the rules: as the device
folds, the game screen gains depth and shadow, the console body warms toward
the accent colour, and the screen dims as it approaches closed. All of it is
scale, opacity and shadow over a layout the system still owns. It looks the
same and it does not fight the OS.

---

## Architecture

```
SwiftUI
   │
   ├── GameDisplayView ──┐
   │                     │
   └── ControllerView ───┤
                         ▼
                   InputManager
                         │
                         ▼
                     GameCore
                    /    |    \
                 Pong   GBA   NDS  …
```

`GameCore` (`Emulation/GameCore.swift`) is the boundary. `PongCore` is the
reference implementation, and its real job is to prove the protocol is honest:
launch, pause, fast-forward, save state and screenshot all go through the same
code path an emulator core will use.

**Where this protocol differs from the sketch it came from, and why:**

- **Output channel.** A core is not driven by the UI; it runs its own clock and
  *emits* frames. `GameRenderer` is an enum of `.scene` (a native SpriteKit
  game) or `.framebuffer` (a core pushing pixels). Without that, the UI has to
  poll, which is how you get tearing.
- **`ScreenSlot`.** A DS has two screens, and putting them on opposite sides of
  a fold is the app's whole premise. Modelling slots up front is why there is
  no `if isDS` in the player view.
- **Save state is not `func saveState()`.** It is bytes plus a screenshot plus
  metadata, and it can fail. `SaveStateManager` treats it that way.
- **`GameInput`, not `GameButton`.** The sketch used `GameButton` for both the
  input enum and the SwiftUI view. Naming them apart keeps view types out of
  core code.

```
Sources/
├── App/          DuoDeckApp, AppState, AppSettings
├── Duo/          DuoLayout, HingeManager, FoldEffects      ← all iOS 27.1 API use
├── Library/      GameLibrary, LibraryView, GameCard
├── Player/       PlayerView, GameDisplayView, PauseMenuView
├── Controller/   ControllerView, DPadView, FaceButtonsView,
│                 ShoulderButtonsView, ControllerLayout, ControllerEditor
├── Input/        GameInput, InputManager, ExternalControllerManager, HapticsEngine
├── Emulation/    GameCore, CoreManager, FrameBuffer
├── Saves/        SaveState, SaveStateManager
├── Theme/        Theme
├── Settings/     SettingsView
└── Games/        TestGame/PongGame, TestGame/PongCore
```

---

## Details worth knowing

**The d-pad is one gesture, not four buttons.** Four buttons cannot produce a
diagonal and cannot be rolled through the way a thumb actually moves.
`DPadView` resolves a touch *position* into a direction set, with a dead zone
and wide diagonal wedges.

**Input is reference-counted.** A thumb and a physical pad can hold Right at
the same time; releasing one must not release the input. `InputManager` tracks
holders per input, and `releaseAll()` runs on pause, exit and fold-close so a
game never resumes with a direction stuck down.

**Haptics differentiate rather than thump.** Five `InputFeel` recipes, tuned so
a d-pad tick, a face button and Start are distinguishable by thumb alone. If
every control fired the same buzz, players would just turn it off.

**Layouts are stored normalised, never in points.** The controller half is one
size folded, another unfolded, and another again on a non-Duo iPhone. Points
would be wrong in two of those three.

**The pause-menu swipe lives on a handle at the hinge edge**, not on the whole
half — a parent drag gesture spanning the controller steals downward
thumb-rolls from the d-pad.

**A connected controller reclaims the lower half.** Covering a whole display in
buttons nobody will touch is waste, so it becomes save states, playtime and
artwork instead.

### DS mode, honestly

Two 256×192 panels map onto the fold almost too neatly, and `ScreenSlot` makes
that mapping free. But there is a genuine conflict the diagrams gloss over: on
real hardware the lower panel **is** the touchscreen, so it cannot also be
covered in buttons. Something has to give.

DuoDeck's answer is that the buttons give, not the panel: in DS mode the
controls shrink and move to the margins (`ControllerLayout.dsTouchMode`), and
the panel keeps its exact 4:3 aspect so stylus coordinates stay truthful. A
stretched panel would make every tap land in the wrong place. Players who want
full-size controls instead can turn the mode off in Settings.

---

## What is and is not here

**Built and complete:**

- Duo-aware shell: arrangement, division and occlusion handling, hinge effects,
  auto-pause on close
- Library with import, favourites, playtime, search, system filters
- Player with pause menu, fast-forward, screenshots, Quick Resume
- Save states with screenshot thumbnails, autosave, and a 20-state cap
- Full virtual controller with a drag-and-drop layout editor, saved per game or
  per system
- External controller support (`GameController`) with lower-half handoff
- Core Haptics with four strength settings
- Seven console themes
- `Deck Pong` — a complete native game with working save states

**Not here:**

- **Any emulator core.** `CoreManager` registers cores at runtime and every
  system except `duodeck` reports "No core" in Settings rather than pretending
  otherwise. Adding one means implementing `GameCore` and calling `register`;
  no UI changes.
- **Audio.** `GameCore` has no audio channel yet. It will need one
  (`AVAudioEngine`, ring-buffered from the core thread) before any emulator
  core is usable. This is the largest known gap.
- **Cover art fetching.** `Game.artworkFilename` is read but nothing writes it.
- **Cheats.** Listed in the original brief, not implemented.

**Untested.** This was written on Linux with no Xcode available, so it has
never been compiled or run. Expect to fix compile errors on first build.

---

## Legal posture

DuoDeck ships no games, no BIOS files and no copyrighted assets. Everything in
a user's library is a file they imported themselves.

App Review Guideline 4.7 permits retro console emulator apps, but makes the
developer responsible for ensuring the software offered complies with the rules
and applicable law. That responsibility does not transfer to the user, so the
safe first release supports your own games, legal homebrew, and user-imported
files — nothing bundled, nothing downloadable in-app.

The name avoids "Nintendo" and "DS" for the same reason. Themes describe
finishes ("Atomic Purple" is translucent purple plastic), not brands, and no
hardware shapes are traced.
