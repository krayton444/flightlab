# Working in this repository

This is an iOS game that teaches aerodynamics to one specific ten-year-old.
It is not a flight simulator and not a general educational platform. Scope
discipline matters more than feature count.

## Current state

- `Sources/FlightCore/` — the flight model. **Written but never compiled.** It
  is a port of a Python model that was swept numerically and validated; the
  expected values live in `Tests/FlightCoreTests`. The port itself is unverified.
- `Tests/FlightCoreTests/` — regression tests whose expected values are
  measurements from the Python reference, not guesses.
- No app target, no Xcode project, no rendering layer yet.

**First task: make it build and make the tests pass.** If a test fails, assume
the Swift port is wrong before assuming the expected value is wrong. The Python
reference is in `_validation/` if you need to re-derive anything.

## Non-negotiables

These exist because the game fails at its purpose without them.

1. **Do not simplify the physics into arcade behaviour.** The panel model, the
   `omega x r` rotational velocity terms, and the flat-plate post-stall blend
   all earn their keep. Removing the rotation terms makes the aircraft oscillate
   forever. Removing the post-stall blend makes tumbling produce garbage.
   RK4 stays; forward Euler does not survive a tumble.

2. **Keep `PanelDiagnostic` populated and plumbed to the view.** Angle of
   attack, lift coefficient and stall state are the entire teaching mechanism.
   They are not debug output and they are not an optimisation target.

3. **No quiz. Ever.** No multiple choice, no "what did you learn", no reward
   gated behind a knowledge check. The mechanic is the lesson. A child who is
   optimising a quiz has stopped learning aerodynamics.

4. **Part palette stays small.** Nine kinds in `Catalog.PartKind`, offered as
   four rows in `PlaneBuild` (wing, tail, body, nose). Adding a part
   is a design decision requiring justification, not a content task. Retire any
   part that never changes a player's decision.

5. **Meters, not numbers, in the child-facing UI.** Static margin is a
   red-to-green bar. A figure like "11.4%" may appear in an optional detail
   panel; it must never be the primary readout. The one exception, at
   the owner's ask (Dec 18): how far it has flown and how high it is are
   shown in feet beside the meters, and the end card gives distance flown,
   best and how far to the next star flag, in feet. The bars stay; the feet are
   in addition.

6. **One new variable per level.** If a level introduces two things at once the
   feedback is ambiguous and nothing is learned.

## Conventions

- Body frame: **+x forward out of the nose, +y up.** Aft is negative x. This
  trips everyone up; `testStaticMarginSignConvention` guards it.
- World frame: +X right, +Y up. Pitch is nose-up from +X.
- SI throughout the model. Convert to points only at the rendering boundary.
- What he reads is in feet (distance, altitude, the poles, the end card).
  Convert with `Feet` / `FeetText`, at the display only.
- Part positions are in body frame from the airframe origin, **not from the CG**
  — the CG moves when the player slides ballast and the parts do not.
- Plane art lives in `App/Assets.xcassets/Plane`, made from the artist's
  part sprites by `tools/prepare_plane_art.py` (which also writes
  `App/PlaneArtGeometry.swift`). `App/PlaneArt.swift` places each sprite from
  the panels, so the drawing stays true to the physics; rerun the tool after
  a redo of the art rather than editing the images or the geometry by hand.
- `FlightCore` must not import SpriteKit, SwiftUI or UIKit. It stays testable
  on the command line.

## Target

iOS 17+, Swift 6, SpriteKit for the flight scene, SwiftUI for the hangar and
shell. 2D side view — this was a deliberate choice: angle of attack is visible
as a literal angle on screen, which is the best teaching affordance available.
Do not refactor toward 3D without being asked.

## Tuning

Constants in `Catalog.swift` were tuned by sweeping. Before changing one, read
`Docs/PHYSICS.md` for what was measured and why the value was chosen, then
re-run the tests. `Simulator.pitchDamping` is the intended knob for playtest
feel; it defaults to 0, which is physically honest and leaves a visible
porpoise.
