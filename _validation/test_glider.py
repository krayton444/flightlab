import math, sys
sys.path.insert(0, '/home/claude/flightlab/_validation')
from aero import Panel, Airframe, State, rk4, cl_cd

def build(cg_x=-0.055, tail=True, wing_inc=2.0, tail_inc=-1.0, mass=1.5):
    panels = [
        Panel("wing", rx=0.0,  ry=0.0,  chord=0.24, span=1.50,
              incidence_deg=wing_inc, cd0=0.018),
        Panel("body", rx=-0.20, ry=0.0, chord=1.00, span=0.06,
              incidence_deg=0.0, cd0=0.06, is_body=True),
    ]
    if tail:
        panels.append(Panel("tail", rx=-0.75, ry=0.0, chord=0.12, span=0.45,
                            incidence_deg=tail_inc, cd0=0.020))
    return Airframe(panels, mass=mass, inertia=0.18, cg_x=cg_x)

def neutral_point(af):
    num = den = 0.0
    for p in af.panels:
        w = p.cl_alpha * p.area
        num += w * p.rx
        den += w
    return num / den

def sim(af, v0=11.0, theta0=0.0, t_end=20.0, dt=1/240., elevator=0.0, log_every=1.0):
    s = State(x=0, y=100, vx=v0*math.cos(theta0), vy=v0*math.sin(theta0),
              theta=theta0, q=0.0)
    t = 0.0
    rows = []
    next_log = 0.0
    while t < t_end and s.y > 0:
        if t >= next_log:
            spd = math.hypot(s.vx, s.vy)
            gamma = math.atan2(s.vy, s.vx)
            wing = af.panels[0]
            rows.append((t, spd, math.degrees(s.theta), math.degrees(gamma),
                         math.degrees(wing.last_alpha), s.y, wing.last_stalled))
            next_log += log_every
        s = rk4(s, af, dt, elevator)
        t += dt
    return s, rows, t

print("=== reference glider ===")
af = build()
mac = 0.24
np_x = neutral_point(af)
sm = (np_x - af.cg_x) / mac
print(f"neutral point  x = {np_x:+.4f} m")
print(f"CG            x = {af.cg_x:+.4f} m")
print(f"static margin   = {sm*100:.1f}% MAC")
wl = af.mass*9.81/0.36
print(f"wing loading    = {wl:.1f} N/m^2")
vstall = math.sqrt(2*af.mass*9.81/(1.225*0.36*1.15))
print(f"approx V_stall  = {vstall:.1f} m/s")
print()

s, rows, t = sim(af, v0=11.0, t_end=30.0, log_every=2.0)
print(f"{'t':>5} {'V':>6} {'pitch':>7} {'gamma':>7} {'AoA_w':>7} {'alt':>7}  stall")
for r in rows:
    print(f"{r[0]:5.1f} {r[1]:6.2f} {r[2]:+7.2f} {r[3]:+7.2f} {r[4]:+7.2f} {r[5]:7.2f}  {r[6]}")
# steady glide ratio from last 5 s
print()
