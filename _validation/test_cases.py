import math, sys
sys.path.insert(0, '/home/claude/flightlab/_validation')
from aero import Panel, Airframe, State, rk4

def build(cg_x=-0.055, tail=True, wing_inc=2.0, tail_inc=-1.0, mass=1.5):
    panels = [Panel("wing", 0.0, 0.0, 0.24, 1.50, wing_inc, cd0=0.018),
              Panel("body", -0.20, 0.0, 1.00, 0.06, 0.0, cd0=0.06, is_body=True)]
    if tail:
        panels.append(Panel("tail", -0.75, 0.0, 0.12, 0.45, tail_inc, cd0=0.020))
    return Airframe(panels, mass=mass, inertia=0.18, cg_x=cg_x)

def static_margin(af, mac=0.24):
    num = den = 0.0
    for p in af.panels:
        w = p.cl_alpha * p.area
        num += w * p.rx; den += w
    np_x = num/den
    return (af.cg_x - np_x)/mac, np_x

def run(af, v0=11.0, theta0=0.0, t_end=25.0, dt=1/240.):
    s = State(x=0, y=120, vx=v0*math.cos(theta0), vy=v0*math.sin(theta0),
              theta=theta0, q=0.0)
    t=0.0; peak_q=0.0; max_pitch=0.0; stall_time=0.0; tumbled=False
    gammas=[]
    while t < t_end and s.y > 0:
        s = rk4(s, af, dt); t += dt
        peak_q = max(peak_q, abs(s.q))
        # unwrap pitch to detect tumbling
        if abs(s.theta) > math.radians(200): tumbled = True
        max_pitch = max(max_pitch, abs(math.degrees(s.theta)))
        if af.panels[0].last_stalled: stall_time += dt
        if t > t_end*0.5:
            gammas.append(math.atan2(s.vy, s.vx))
    gl = -1.0/math.tan(sum(gammas)/len(gammas)) if gammas else 0.0
    return dict(t=t, alt=s.y, peak_q=math.degrees(peak_q), max_pitch=max_pitch,
                stall_frac=stall_time/t, tumbled=tumbled, glide=gl)

def show(label, af, **kw):
    sm, npx = static_margin(af)
    r = run(af, **kw)
    print(f"{label:<26} SM={sm*100:+6.1f}%  flight={r['t']:5.1f}s  "
          f"L/D={r['glide']:5.1f}  peak_q={r['peak_q']:6.0f}d/s  "
          f"maxpitch={r['max_pitch']:6.0f}d  stall={r['stall_frac']*100:4.0f}%  "
          f"tumble={r['tumbled']}")

print("Launch from 120 m, 11 m/s level, no control input, 25 s cap\n")
show("reference (CG -0.055)",  build())
show("CG forward (-0.085)",    build(cg_x=-0.085))
show("CG far forward (-0.12)", build(cg_x=-0.120))
show("CG aft (-0.030)",        build(cg_x=-0.030))
show("CG at NP (-0.086)",      build(cg_x=-0.0859))
show("CG behind NP (-0.10)",   build(cg_x=-0.100))
print()
show("NO TAIL (cg -0.055)",    build(tail=False))
show("NO TAIL (cg -0.12)",     build(tail=False, cg_x=-0.12))
print()
show("slow launch 7 m/s",      build(), v0=7.0)
show("slow launch 6 m/s",      build(), v0=6.0)
show("nose-high launch +25d",  build(), v0=9.0, theta0=math.radians(25))
show("heavy (3.0 kg)",         build(mass=3.0))
