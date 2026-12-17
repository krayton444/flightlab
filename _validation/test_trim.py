import math, sys
sys.path.insert(0, '/home/claude/flightlab/_validation')
from aero import Panel, Airframe, State, rk4

def build(cg_x=-0.055, tail=True, wing_inc=2.0, tail_inc=-1.0, mass=1.5, kq=0.0):
    panels = [Panel("wing", 0.0, 0.0, 0.24, 1.50, wing_inc, cd0=0.018),
              Panel("body", -0.20, 0.0, 1.00, 0.06, 0.0, cd0=0.06, is_body=True)]
    if tail:
        panels.append(Panel("tail", -0.75, 0.0, 0.12, 0.45, tail_inc, cd0=0.020))
    af = Airframe(panels, mass=mass, inertia=0.18, cg_x=cg_x)
    af.kq = kq
    return af

def sm_of(af, mac=0.24):
    num=den=0.0
    for p in af.panels:
        w=p.cl_alpha*p.area; num+=w*p.rx; den+=w
    return (af.cg_x-num/den)/mac

def run(af, v0=11.0, t_end=40.0, dt=1/240., theta0=0.0):
    s=State(x=0,y=400,vx=v0*math.cos(theta0),vy=v0*math.sin(theta0),theta=theta0,q=0.0)
    t=0.0; hist=[]
    while t<t_end and s.y>0:
        s=rk4(s,af,dt); t+=dt
        hist.append((t, math.hypot(s.vx,s.vy), math.degrees(math.atan2(s.vy,s.vx)),
                     math.degrees(s.theta), math.degrees(af.panels[0].last_alpha)))
    return hist

print("TRIM SWEEP  (last 10 s averaged, phugoid-averaged)\n")
print(f"{'CG x':>8} {'SM%':>7} {'V':>6} {'gamma':>7} {'AoA':>6} {'L/D':>6} {'sink':>6} {'g-range':>14}")
for cg in (-0.020,-0.030,-0.040,-0.055,-0.070,-0.080,-0.086,-0.100):
    af=build(cg_x=cg)
    h=run(af)
    tail=[r for r in h if r[0]>h[-1][0]-10]
    if not tail: continue
    V=sum(r[1] for r in tail)/len(tail)
    g=sum(r[2] for r in tail)/len(tail)
    a=sum(r[4] for r in tail)/len(tail)
    gmin=min(r[2] for r in tail); gmax=max(r[2] for r in tail)
    ld = -1/math.tan(math.radians(g)) if abs(g)>1e-6 else 0
    sink = V*math.sin(math.radians(-g))
    print(f"{cg:+8.3f} {sm_of(af)*100:+7.1f} {V:6.2f} {g:+7.2f} {a:+6.2f} {ld:6.1f} {sink:6.2f} "
          f"{gmin:+6.1f}..{gmax:+6.1f}")

print("\nTIMESTEP STABILITY (reference airframe, 40 s glide)")
ref=[r[1] for r in run(build(),dt=1/240.)][-1]
for dt in (1/30., 1/60., 1/120., 1/240., 1/480.):
    h=run(build(),dt=dt)
    print(f"  dt=1/{1/dt:>4.0f}  final V={h[-1][1]:6.3f}  alt={400-sum(1 for _ in h)*0:.0f} "
          f" drift vs 1/240: {h[-1][1]-ref:+.4f} m/s")

print("\nTIMESTEP STABILITY IN A TUMBLE (no tail)")
for dt in (1/30., 1/60., 1/120., 1/240.):
    try:
        h=run(build(tail=False),dt=dt)
        bad = any(not math.isfinite(r[1]) for r in h)
        print(f"  dt=1/{1/dt:>4.0f}  survived {h[-1][0]:5.1f}s  maxV={max(r[1] for r in h):7.2f}  nan={bad}")
    except Exception as e:
        print(f"  dt=1/{1/dt:>4.0f}  EXPLODED: {e}")
