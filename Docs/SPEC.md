# Game design

## Who this is for

One ten-year-old. Upper end of the concrete-operational band: he can hold two
or three variables at once, reason fluently about things he can see and move,
handle comparative quantities ("this wing is bigger"), and will be insulted by
anything that talks down to him. Real terminology is welcome — *angle of attack*,
*stall*, *lift*, *drag*, *centre of gravity* — because knowing the real words is
part of the appeal at that age. Abstract relationships are not: "move the weight
back and the nose comes up" lands, "the pitching moment coefficient goes
negative" does not.

## What success looks like

He can look at an aircraft that flew badly and say why. Not compute why — say
why. If he can point at a replay and tell you the tail was doing nothing because
the wing was blanking it, the game has worked.

He will not come out able to calculate lift. That is fine, and trying to force it
is how these games fail.

## The loop

**Hangar → Predict → Fly → Replay**

1. **Hangar.** Pick parts, place them, slide the ballast. Live readouts update
   as he builds: a stability bar, a weight indicator, a balance-point marker
   shown on a seesaw. Nothing is blocked — he can build something that cannot
   possibly fly and the game will let him launch it.
2. **Predict.** Before launch he taps the spot on the ground where he thinks
   it will land; a red pole every 100 ft gives him something to read it
   against. This step is not optional and it is not skippable.
3. **Fly.** Side view, aircraft roughly centred, world scrolling past. One
   control: pitch, as a vertical drag or a two-button pair. Flight lasts
   15–40 seconds.
4. **Replay.** The flight replays at quarter speed with force vectors drawn —
   lift and drag arrows on each surface, the velocity vector, the angle of
   attack as a literal angle between two lines. His guess stands on the
   ground as a flag, so he sees the glider reach it or fall short. He can
   scrub it.

The replay is where the learning happens. The flight is just the thing that
generates something to look at.

## The prediction mechanic

This is the single most important design decision in the game and the thing
most educational games omit.

Feedback alone does not teach. Prediction followed by feedback does — the
learner has to commit to a belief before reality corrects it, or the correction
has nothing to attach to. So: tap where it'll land, then watch.

It began as a line drawn along the whole flight. On a phone held upright the
course is a thin strip along the bottom of the screen and drawing on it is
fiddly, so it became one tap on the landing spot, with the camera zooming in
round his finger while it's down. The landing spot is where the line was
scored hardest anyway.

Score the *gap* between prediction and reality, not just distance flown. A child
who predicts a bad flight accurately has understood something, and the game
should say so. Over a few sessions the gap shrinking is the actual measure of
whether this worked.

## Progression

One new variable per level. Never two.

**1 — Throw it.** A finished glider, no building. Pitch control only. Goal:
reach a distant marker. Teaches that pulling up trades speed for height and
that there is a limit.

**2 — Balance.** One slider: ballast position. Same airframe. Forward is fast
and steep, aft is slow and floaty, too far aft tumbles. Goal: hit a distance
that is only reachable near the sweet spot. The measured gradient is in
`PHYSICS.md` — the cliff between −0.060 and −0.070 is the lesson, and he is
meant to find it by going too far.

**3 — Take the tail off.** One tap. The aircraft tumbles immediately and
completely legibly. Put it back, move it closer to the wing, watch it get worse.
Best lesson-per-line-of-code in the whole game. Teaches what the tail is *for*,
which nothing else does.

**4 — Wing size.** Three wings. Big flies slow and floaty, small flies fast and
sinks. First real trade-off: a course with both a tight gap (wants speed) and a
long glide (wants a big wing) so no single choice wins.

**5 — Power.** A propeller. Thrust buys climb, but the motor is nose weight and
shifts the CG forward — so adding power makes the aircraft fly faster and
steeper for two separate reasons, and he has to re-balance. This is the first
level where two systems interact, which is why it is last.

Further levels should introduce nothing new; they should recombine these in
courses that demand different compromises.

## Interface rules

- **Meters, not numbers.** Static margin is a red-to-green bar. Weight is a
  bar. An optional detail panel can show figures for a child who wants them —
  and he might — but the primary readout is always graphical. Distance and
  altitude are the exception: they are shown in feet beside the meters, the
  poles carry their distance in feet, and the end card says how far it flew,
  his best, and how far off his guess was. Feet because that's what he
  measures things in; the model stays in metres underneath.
- **Nothing is blocked.** He can build a tailless nose-heavy brick and launch
  it. The game's job is to make the failure legible, not to prevent it.
- **Failure is cheap and fast.** Crash to relaunch in under two seconds. No
  penalty, no lives, no waiting.
- **Name and save aircraft.** Ownership is most of the replay value at this
  age. A hangar of named planes he built is the thing he will show people.
- **No timers, no streaks, no energy.** Nothing that creates pressure to play
  when he doesn't want to.

## What to draw in the replay

In rough priority order:

1. Velocity vector and chord line, with the angle between them filled in — this
   *is* angle of attack, and seeing it as an angle is the whole trick.
2. Wing colour ramping red as `stallSeverity` rises, with the lift arrow
   visibly collapsing at the break.
3. Lift and drag arrows per surface, scaled to force.
4. CG marker and neutral-point marker on the same axis, so the relationship
   between them is spatial rather than numerical.
5. His guess, as a flag on the ground, against where it actually came down.

## Players and ghosts

Up to four players pass one device round, a throw each per turn. Players are
known by a colour they pick (no names), and the planning screen says whose
turn it is.

- **Alone**, his best flight is a gold ghost: a see-through glider flying the
  same course beside his, its path drawn faintly and a pin where it came
  down. It is kept on the device between launches.
- **Two to four**, each player races everyone else's best flight as a ghost
  in that player's colour. Their own best isn't shown; the point is to see
  someone else's flight and beat it.
- The score is distance flown. The end card shows each player's best, a
  crown on whoever's best is farthest in the game, and after the last player
  in a round, a trophy line for whoever flew farthest in that round:
  "Green wins round 2!". A new player count starts a new game, with player 1
  keeping their own setup; Start over keeps the colours and clears the
  scores.
- A group game never changes the one-player best or its ghost. A best saved
  before ghosts came in has no ghost, so until it's beaten the gold ghost is
  labelled "Your ghost", not "Your best".
- Each player keeps their own guess and ballast between turns.
- Ghosts are hidden in the replay, which is for his own flight.

## Explicitly out of scope

- 3D. Decided against; see `CLAUDE.md`.
- Online multiplayer, leaderboards, accounts, cloud sync. (Taking turns on
  one device is in; see Players and ghosts.)
- In-app purchase of any kind.
- Any form of quiz or knowledge check.
- Realistic aircraft, liveries, or anything licensed.
- Yaw, roll, sideslip. The model is 2D and the lessons do not need them.
