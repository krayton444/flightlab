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

**Hangar → Fly → Replay**

1. **Hangar.** Pick parts, paint and a name, slide the ballast. Live readouts
   update as he builds: a balance track coloured by what the plane does
   hands-off at each setting, and the balance point shown on a seesaw.
   Nothing is blocked — he can build something that cannot possibly fly and
   the game will let him launch it.
2. **Fly.** Side view, aircraft roughly centred, world scrolling past. One
   control: pitch, as a vertical drag or a two-button pair. Three gold star
   flags stand on the course at 600, 1,000 and 1,400 ft; each one he flies
   past is a star, counted from where the flight ends: a flag lit on the way
   goes dark again if the wreck ends up short of it. Flight lasts 15–40
   seconds.
3. **Replay.** The flight replays at quarter speed with force vectors drawn —
   lift and drag arrows on each surface, the velocity vector, the angle of
   attack as a literal angle between two lines. He can scrub it.

The replay is where the learning happens. The flight is just the thing that
generates something to look at.

## Stars, and the prediction step that was dropped

The first versions asked him to tap where it would land before every launch,
on the theory that a prediction gives feedback something to attach to. After
the playtests the owner dropped it (Dec 18): he flies it himself, so where it
lands is a matter of how he flies, not a belief about the aircraft, and the
step added little. Stars now come from distance: fly past a flag, light it.
The hangar's balance track does the predicting instead — it shows ahead of
time what the plane will do with nobody flying it, and the flight shows
whether that was right.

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
  poles and star flags carry their distance in feet, and the end card says
  how far it flew, his best, and how far to the next star. Feet because that's what he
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
5. The star flags on the ground, lit for the ones he reached.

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
- Each player keeps their own plane (parts, paint, name) and ballast between
  turns.
- Ghosts are hidden in the replay, which is for his own flight.

## Missions

Behind the gold goal button: fly far (the star flags), land on the strip
(700 to 850 ft) and the bomb run.

The bomb run (Dec 20, asked for by the owner because the boys like
explosions):

- A 0.5 kg finned bomb hangs under the wing, a third of the starting
  glider's weight. It is real weight in the model: the glider flies faster
  and steadier with it, and lighter once it is gone.
- A Drop button lets it go. It keeps the glider's speed and has little drag,
  so it lands well ahead of where it was let go (about 70 ft from 20 m up).
  An orange line follows it down and a dotted line drops straight down from
  where he let go, so the gap is on screen. The end card says how far it
  carried on forward. That gap is the lesson: let go early.
- The camera follows the bomb down. It goes off where it hits the grass or
  the old shed standing on the target, and the run ends there: a cartoon
  explosion, a shake, and the end card ("Boom!") a moment later.
- Stars come from the target's rings, as before (10, 25 and 60 ft). The
  shed shows them: one star rocks and scorches it, two blow the roof and a
  wall off, three flatten it into a burning pile.
- The replay follows the glider until the drop, then the bomb, then plays
  the explosion.

### Bomb-run stages (Dec 20)

The boys liked the bomb run best, so it became the main game: a ladder of
stages, each adding one new thing to learn, and a new player starts there.
Fly far and the strip landing stay as free play in the goal menu.

1. **Drop early.** The usual cliff, a bigger shed with wider rings (15, 35
   and 75 ft). The lesson the bomb run already taught: let go early.
2. **High cliff.** A 50 m (165 ft) cliff, the usual shed. A longer fall
   carries the bomb farther, so he lets go much earlier (hands off, about
   100 ft ahead instead of 70). The end card says how high he let go. On
   the high cliff the live camera may pull back to 7x (4x elsewhere) so the
   target stays in view from up there.
3. **Wind.** The high cliff with a 4 m/s (9 mph) head- or tailwind, picked
   fresh for each throw. Windsocks on the cliff and short of the target show
   which, and a badge at the top while flying. The wind moves the air in the
   model (`Simulator.windX`), so the plane flies the same through the air and
   crosses the ground faster or slower: a slow-flying plane (a big wing, a
   tail-heavy balance) is pushed around more. The end card says how far the
   wind moved the bomb against still air.
4. **Moving truck.** The high cliff, and a truck driving away down the road
   at 4 m/s. Stars come from rings round wherever the truck was when the
   bomb went off; it drives about 30 ft while the bomb falls. One star
   bounces and scorches it, two blow its box off, three flip it.

Stars on a stage open the next; best stars per stage are kept on the
device (in a group game, player 1's stars).

Aiming view (Dec 20): once the target is within 90 m ahead and the bomb is
still on, the live camera pulls back (up to 15x) to frame the plane and
the target together. Upright and on an iPad, the grass sits just above the
Drop button and the wind badge in the middle of the bottom edge. On a phone
on its side the screen is too short for that, so the Drop controls move to
the bottom-left corner, behind the plane, and the grass goes down to the
edge; the target is always ahead of the plane, so it never passes behind
them. The plane stays clear of the meters, either under them near the left
edge or beside them, whichever needs the closer zoom to fit the plane and
the target (at the zoom limit, the one that comes nearest); a change
between the two glides rather than jumps. The plane is drawn up to three times its size
out there. On an upright phone that fits
the stage 3 tailwind lead (about 45 m). Where the target still doesn't fit,
a red arrow at the screen's edge points to it with how far ahead it is
("Truck 120 ft"); it goes once the whole target is on screen, clear of the
Drop controls, or behind him.
The wind badge sits just above the Drop button. Two rules the owner asked for:

- **Flying into the target doesn't count.** The plane (and its bomb, if
  still on) blows up where it hits, the target only rocks, and the end card
  says so: no stars.
- **The blast can reach the plane.** Let go low and the plane is still right
  above the bomb when it goes off. Within 6 m (20 ft) the blast rattles it,
  in a puff of soot, and costs a star; within 3 m it wrecks it and earns
  nothing. Hands off from stage 1 he lets go about 18 m up, well clear.

## Explicitly out of scope

- 3D. Decided against; see `CLAUDE.md`.
- Online multiplayer, leaderboards, accounts, cloud sync. (Taking turns on
  one device is in; see Players and ghosts.)
- In-app purchase of any kind.
- Any form of quiz or knowledge check.
- Realistic aircraft, liveries, or anything licensed.
- Yaw, roll, sideslip. The model is 2D and the lessons do not need them.
