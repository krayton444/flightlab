# Flight model

A 2D rigid body with three degrees of freedom: translation in x and y, and
pitch. Aerodynamic forces come from summing contributions of individual
panels — the same strip-theory approach Kerbal Space Program and SimplePlanes
use, which is what lets an arbitrary player-built airframe fly without any
precomputation.

## Why this approach

Stability is not scripted. A tail mounted well aft of the centre of gravity
generates a restoring moment automatically, because when the nose pitches up
the tail's local flow angle changes more than the wing's. Remove the tail and
the aircraft tumbles — not because a rule says so, but because nothing is
generating a restoring moment any more. That emergence is what makes the game
teach rather than assert.

## Per-panel force

For each panel, with `r` the offset from panel aerodynamic centre to CG:

```
u = v_body + omega x r            local flow velocity
alpha = incidence - atan2(u_y, u_x)
q_dyn = 0.5 * rho * |u|^2
L = q_dyn * S * C_L(alpha)        normal to local flow
D = q_dyn * S * C_D(alpha)        opposing local flow
M += r_x * F_y - r_y * F_x
```

The `omega x r` term is what produces natural pitch damping. Drop it and the
aircraft oscillates forever.

## Coefficients

Attached flow:

```
C_L = a * alpha,      a = 2*pi*AR / (AR + 2)
C_D = C_D0 + C_L^2 / (pi * AR * e)
```

Past the stall break (14 deg by default), the model blends over a 10 degree
band into a flat plate:

```
C_L = 2 * sin(alpha) * cos(alpha)
C_D = 2 * sin^2(alpha)
```

The flat-plate tail is not cosmetic. A ten-year-old will tumble the aircraft
constantly, and without a model valid through the full ±180 degrees the forces
go nonsensical and the failure looks like a bug rather than a consequence.

Fuselage panels get their lift slope derated to 15%. A slab-sided body does
make lift, but treating it as a wing makes the aircraft fly on its fuselage.

## Reference airframe

Model-aircraft scale, chosen because the dynamics are slow enough to watch. A
paper-aeroplane scale has a short-period mode too fast to perceive; airliner
scale is slower still but unrelatable.

| | |
|---|---|
| Mass | 1.5 kg |
| Pitch inertia | 0.18 kg·m² |
| Wing | chord 0.24 m, span 1.50 m, +2° incidence |
| Tail | chord 0.12 m, span 0.45 m, −1° incidence, 0.75 m aft |
| Wing loading | 40.9 N/m² |
| Neutral point | x = −0.0859 m |
| Stall speed | ≈ 7.6 m/s |

Decalage is +3° (wing +2, tail −1). A sweep of alternatives — larger tails,
greater decalage, higher stall angles — all produced *narrower* behavioural
range. This configuration gives the widest spread of visible outcomes across
the ballast travel, which is what the game is actually optimising for.

## Measured behaviour across the ballast range

Launched level at 11 m/s, no control input, trim values averaged over the final
10 seconds to remove the phugoid:

| CG x | Static margin | Trim speed | Glide angle | L/D | Character |
|---|---|---|---|---|---|
| −0.020 | +27% | 14.4 m/s | −6.4° | 8.9 | nose-heavy, fast, steep |
| −0.030 | +23% | 13.2 m/s | −5.7° | 10.1 | |
| −0.040 | +19% | 12.0 m/s | −5.3° | 10.9 | |
| −0.055 | +13% | 9.8 m/s | −4.7° | 12.3 | **best glide** |
| −0.060 | +11% | 8.6 m/s | −1.6° | — | floaty, porpoises heavily |
| −0.070 | +7% | departs | | | tumbles |
| −0.086 | 0% | departs | | | CG at neutral point |

The gradient is monotonic up to the cliff, and the cliff is deliberate. Moving
ballast aft always improves glide — right up until it doesn't. That shape is
true of real aircraft and it is a far better lesson than a safe plateau.

Departure happens at a positive static margin (around +8–10%) rather than at
zero, because an aft CG trims at a higher angle of attack, which brings the wing
closer to its stall break; the aircraft stalls and departs before it becomes
statically unstable. This is real behaviour, not a modelling artefact.

## Parts and the hands-off check

The parts picker (`PlaneBuild`) swaps parts on the reference glider rather
than building from nothing. `Catalog.airframe(for:ballast:)` starts from the
reference airframe at the ballast setting and adds the difference each swap
makes to mass, balance point and pitch inertia; the panels are the chosen
parts'. So the reference build is exactly `Catalog.referenceGlider` at every
ballast setting (a test holds this), and the ballast slider still means "where
the reference glider's balance point would be". A nose weight pulls the balance
point forward, a short body moves the tail in, a bigger tail moves the neutral
point aft, no tail leaves it ahead of any balance point, and the propeller
gives thrust for the first `Catalog.motorSeconds` (5 s) of a flight.

The balance track in the hangar is measured, not estimated. `HandsOff` flies
each build hands-off at 24 ballast settings (every 5 mm from −0.130 to
−0.015 m), launched level at 11 m/s from 30 m, and sorts each into:

- **tumbles** — pitch passes 90°;
- **twitchy** — after settling, speed falls under 1.08 × stall speed
  (porpoising into the stall);
- **dives** — steady, but arrives faster or steeper than a gentle touchdown;
- **steady** — steady and lands gently.

For the reference glider that reads tumbles to −0.070, twitchy at −0.065 and
−0.060, steady from −0.055 to −0.020, dives at −0.015, which matches the
table above. Some builds have no steady stretch at all (no tail; a small wing
with a nose weight dives at every setting). That is the honest answer for
those builds and the track shows it.

## Integrator

Classical RK4 on the six-element state. Validated stable at every timestep from
1/480 to 1/30 s, including through a full tumble: speed drift between 1/30 and
1/240 over a 40 second glide is under 0.01 m/s, and nothing diverges. **The sim
can run on the display frame clock with no substepping.** Forward Euler does
not survive a tumble; do not substitute it.

## Known tuning knobs

- `Simulator.pitchDamping` — defaults to 0. The phugoid is genuinely lightly
  damped at L/D 12, so a well-trimmed aircraft porpoises for 20+ seconds. This
  is physically honest and visibly instructive, but may outlast a child's
  patience. Raise it if playtesting says so.
- `Panel.stallAngle` — 14° default. Raising it widens the usable CG band but
  flattens the cliff.
- Wing incidence and tail incidence — changing decalage shifts the whole
  stable band; re-run the sweep rather than guessing.

## Reference implementation

`_validation/` holds the Python model the Swift was ported from, plus the sweep
scripts that produced every number above. `python3 -I _validation/test_trim.py`
regenerates the table. Keep it: when a tuning question comes up, sweeping in
Python is far faster than rebuilding the app.
