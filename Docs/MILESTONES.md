# Build order

Each milestone is independently demonstrable. Do not start the next until the
current one runs on a device.

## M0 — Make it build

Create the Xcode project (or `project.yml` for XcodeGen, preferred — it keeps
the project file diffable). Get `FlightCore` compiling and every test in
`FlightCoreTests` passing.

The Swift in `Sources/` has never been compiled. Expect port errors. Expected
values in the tests come from a validated Python reference; trust them over the
Swift.

Done when: `swift test` is green.

## M1 — It flies on screen

SpriteKit scene. Reference glider, fixed, no building. Pitch control by vertical
drag. Scrolling ground, altitude and speed shown as bars. Crash detection and a
relaunch button.

Done when: he can fly it and it feels like an aircraft rather than a sprite on a
curve.

## M2 — The replay

Record every `SimulationFrame`. Quarter-speed playback with a scrubber. Draw the
velocity vector, the chord line, and the angle between them. Wing reddens with
`stallSeverity`.

This is the teaching layer. Build it before the builder — a fixed aircraft with
a good replay teaches more than a builder with no replay.

Done when: you can stall it deliberately and see exactly where the lift went.

## M3 — Prediction

Pre-launch tap on the ground where he thinks it'll land (it started as a
drawn line; see SPEC). The flag stays up through the flight and the replay.
Score the miss.

Done when: predicting badly feels bad and predicting well feels good, with no
text explaining either.

## M4 — Ballast

One slider. Stability bar and balance-point marker in the hangar. CG and neutral
point drawn on the same axis in the replay.

Levels 1 and 2 are now playable. **Stop here and watch him play before building
anything else.** Everything past this point is a guess until then.

## Between M4 and M5 — Players and ghosts

Asked for by the owner after the first playtest: one to four players taking
turns, each racing the others' best flights as ghosts (see SPEC). Game rules
in `Sources/FlightGame/Players.swift`, tested on the command line.

## M5 — The builder

Part placement with snapping. The nine kinds in `Catalog.PartKind`. Remove-part
gesture — this is what makes level 3 work. Save and name aircraft.

The builder UI is the largest single chunk of work in the project, which is
exactly why it comes after the thing that teaches.

## M6 — Wings and power

Levels 4 and 5. Three wing sizes, propeller with its nose-weight consequence.
Courses that demand compromise.

## Later, if he's still interested

- Air that moves: thermals and ridge lift, as a vertical velocity field added
  to local flow. Small change to the model, large change to the game.
- A wind tunnel mode: hold the aircraft fixed, sweep angle of attack, watch the
  lift curve draw itself. Teaches the coefficient curve directly, and is maybe
  thirty lines on top of what already exists.
- Let him change wing incidence directly rather than only ballast.
