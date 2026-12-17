# FlightLab

An iOS game that teaches aerodynamics and trajectory to a ten-year-old, by
building aircraft from parts and flying them in 2D side view.

Working title. He should name it.

## The idea in one paragraph

Games teach intuition well and formalism badly — Kerbal players understand
orbital mechanics viscerally and cannot write the vis-viva equation, and that
trade is fine. The problem specific to aerodynamics is that the governing
quantities are invisible and the dynamics are fast: a stall resolves in under a
second, so cause and effect come unglued. So the entire design is about making
the invisible visible and slowing it down — build, *predict*, fly, then watch
the replay at quarter speed with the force vectors drawn.

## Layout

```
Sources/FlightCore/     flight model, no UI dependencies
Tests/FlightCoreTests/  regression tests against validated values
Docs/SPEC.md            game design and level progression
Docs/PHYSICS.md         the model, the constants, and what was measured
Docs/MILESTONES.md      build order
CLAUDE.md               conventions and non-negotiables for agents
_validation/            Python reference model and sweep scripts
```

## State

Flight model written and numerically validated in Python; the Swift port is
untested and has never been compiled. No app target yet. Start at
`Docs/MILESTONES.md` M0.

## The one thing not to get wrong

`PanelDiagnostic` carries angle of attack, lift coefficient and stall state out
of the model so the view can draw them. That plumbing is the product. Everything
else is a vehicle for it.
