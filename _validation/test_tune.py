import math, sys
sys.path.insert(0,'/home/claude/flightlab/_validation')
from aero import Panel, Airframe, State, rk4

def build(cg_x, wing_inc, tail_inc, tail_area_mult=1.0, stall=14.0):
    tc, ts = 0.12*math.sqrt(tail_area_mult), 0.45*math.sqrt(tail_area_mult)
    panels=[Panel("wing",0.0,0.0,0.24,1.50,wing_inc,cd0=0.018,alpha_stall_deg=stall),
            Panel("body",-0.20,0.0,1.00,0.06,0.0,cd0=0.06,is_body=True),
            Panel("tail",-0.75,0.0,tc,ts,tail_inc,cd0=0.020,alpha_stall_deg=stall)]
    return Airframe(panels,mass=1.5,inertia=0.18,cg_x=cg_x)

def sm_of(af,mac=0.24):
    n=d=0.0
    for p in af.panels: w=p.cl_alpha*p.area; n+=w*p.rx; d+=w
    return (af.cg_x-n/d)/mac

def stable(af, t_end=30.0, dt=1/120.):
    s=State(x=0,y=400,vx=11.0,vy=0,theta=0,q=0)
    t=0.0; ok=True
    while t<t_end and s.y>0:
        s=rk4(s,af,dt); t+=dt
        if abs(math.degrees(s.theta))>90: return False,0,0
    V=math.hypot(s.vx,s.vy); g=math.degrees(math.atan2(s.vy,s.vx))
    return True, V, g

print("Finding the widest usable CG band. '.'=stable  X=departs\n")
configs=[("wing+2 tail-1  (ref)",2.0,-1.0,1.0,14.0),
         ("wing+3 tail-2",       3.0,-2.0,1.0,14.0),
         ("wing+4 tail-3",       4.0,-3.0,1.0,14.0),
         ("wing+3 tail-2 bigtail",3.0,-2.0,1.6,14.0),
         ("wing+4 tail-3 bigtail",4.0,-3.0,1.6,14.0),
         ("wing+4 tail-3 stall18",4.0,-3.0,1.6,18.0)]
cgs=[-0.02-0.01*i for i in range(12)]
print(f"{'config':<24}"+"".join(f"{c:+6.2f}" for c in cgs))
for name,wi,ti,tm,st in configs:
    row=""
    band=[]
    for cg in cgs:
        af=build(cg,wi,ti,tm,st)
        s,V,g=stable(af)
        row+=f"{'   .  ' if s else '   X  '}"
        if s: band.append((cg,sm_of(af),V,g))
    print(f"{name:<24}{row}")
    if band:
        print(f"{'':<24}  SM band {band[-1][1]*100:+.0f}%..{band[0][1]*100:+.0f}%  "
              f"V {band[-1][2]:.1f}-{band[0][2]:.1f} m/s  "
              f"gamma {band[-1][3]:+.1f}..{band[0][3]:+.1f} deg")
