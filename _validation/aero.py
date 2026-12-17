"""
2D panel-based flight model validation.
Body frame: +x forward (nose), +y up.
World frame: +X right, +Y up. Pitch theta measured nose-up from +X.
Pitch rate q is positive nose-up (CCW, +z out of screen).
"""
import math

RHO = 1.225
G = 9.81


def cl_cd(alpha, ar, cd0, cl_alpha, alpha_stall, e):
    """Lift/drag coefficients valid for full 360 deg alpha.

    Linear attached-flow region blended into a flat-plate model past stall,
    so tumbling airframes still produce sane forces.
    """
    a = alpha
    # wrap to [-pi, pi]
    a = (a + math.pi) % (2 * math.pi) - math.pi

    # Flat-plate (fully separated) behaviour
    cl_plate = 2.0 * math.sin(a) * math.cos(a)
    cd_plate = 2.0 * math.sin(a) ** 2

    aa = abs(a)
    if aa <= alpha_stall:
        cl_att = cl_alpha * a
        cdi = (cl_att ** 2) / (math.pi * ar * e)
        return cl_att, cd0 + cdi

    # blend over a 10 deg band past stall
    band = math.radians(10.0)
    t = min(1.0, (aa - alpha_stall) / band)
    # smoothstep
    t = t * t * (3 - 2 * t)

    cl_att = cl_alpha * math.copysign(alpha_stall, a)
    cdi = (cl_att ** 2) / (math.pi * ar * e)
    cd_att = cd0 + cdi

    cl = (1 - t) * cl_att + t * cl_plate
    cd = (1 - t) * cd_att + t * cd_plate
    return cl, cd


class Panel:
    """A lifting surface. Position is relative to the airframe origin, in body frame."""

    def __init__(self, name, rx, ry, chord, span, incidence_deg=0.0,
                 cd0=0.02, e=0.85, alpha_stall_deg=14.0, is_body=False):
        self.name = name
        self.rx = rx
        self.ry = ry
        self.chord = chord
        self.span = span
        self.area = chord * span
        self.incidence = math.radians(incidence_deg)
        self.cd0 = cd0
        self.e = e
        self.alpha_stall = math.radians(alpha_stall_deg)
        self.is_body = is_body
        self.ar = (span * span / self.area) if self.area > 0 else 1.0
        # finite-wing lift slope, per radian
        self.cl_alpha = 2 * math.pi * self.ar / (self.ar + 2.0)
        if is_body:
            self.cl_alpha *= 0.15  # fuselage makes little lift

        # last-computed diagnostics, for the UI layer
        self.last_alpha = 0.0
        self.last_cl = 0.0
        self.last_stalled = False


class Airframe:
    def __init__(self, panels, mass, inertia, cg_x, cg_y=0.0, thrust=0.0):
        self.panels = panels
        self.mass = mass
        self.inertia = inertia
        self.cg_x = cg_x
        self.cg_y = cg_y
        self.thrust = thrust

    def forces(self, vx, vy, q, elevator=0.0):
        """Return (Fx, Fy, M) in BODY frame about the CG.

        vx, vy are body-frame velocity components of the CG.
        elevator in radians, added to tail incidence.
        """
        fx = self.thrust
        fy = 0.0
        m = 0.0

        for p in self.panels:
            # offset from CG
            rx = p.rx - self.cg_x
            ry = p.ry - self.cg_y

            # local flow from rigid-body rotation: v + omega x r
            ux = vx - q * ry
            uy = vy + q * rx
            speed2 = ux * ux + uy * uy
            if speed2 < 1e-6:
                p.last_alpha = 0.0
                p.last_cl = 0.0
                p.last_stalled = False
                continue
            speed = math.sqrt(speed2)

            inc = p.incidence
            if p.name == "tail":
                inc += elevator

            # angle of attack = panel incidence minus flow angle
            flow_angle = math.atan2(uy, ux)
            alpha = inc - flow_angle

            cl, cd = cl_cd(alpha, p.ar, p.cd0, p.cl_alpha, p.alpha_stall, p.e)

            qdyn = 0.5 * RHO * speed2
            lift = qdyn * p.area * cl
            drag = qdyn * p.area * cd

            # lift is perpendicular to local flow, drag along it (opposing)
            cf = ux / speed
            sf = uy / speed
            pfx = -drag * cf - lift * sf
            pfy = -drag * sf + lift * cf

            fx += pfx
            fy += pfy
            m += rx * pfy - ry * pfx

            p.last_alpha = alpha
            p.last_cl = cl
            p.last_stalled = abs(alpha) > p.alpha_stall

        return fx, fy, m


class State:
    __slots__ = ("x", "y", "vx", "vy", "theta", "q")

    def __init__(self, x=0, y=0, vx=0, vy=0, theta=0, q=0):
        self.x, self.y = x, y
        self.vx, self.vy = vx, vy   # WORLD frame
        self.theta, self.q = theta, q

    def copy(self):
        return State(self.x, self.y, self.vx, self.vy, self.theta, self.q)


def derivative(s, af, elevator):
    ct, st = math.cos(s.theta), math.sin(s.theta)
    # world -> body
    vbx = s.vx * ct + s.vy * st
    vby = -s.vx * st + s.vy * ct

    fx, fy, m = af.forces(vbx, vby, s.q, elevator)

    # body -> world
    fwx = fx * ct - fy * st
    fwy = fx * st + fy * ct
    fwy -= af.mass * G

    return (s.vx, s.vy, fwx / af.mass, fwy / af.mass, s.q, m / af.inertia)


def rk4(s, af, dt, elevator=0.0):
    def add(s0, d, h):
        return State(s0.x + d[0] * h, s0.y + d[1] * h,
                     s0.vx + d[2] * h, s0.vy + d[3] * h,
                     s0.theta + d[4] * h, s0.q + d[5] * h)

    k1 = derivative(s, af, elevator)
    k2 = derivative(add(s, k1, dt / 2), af, elevator)
    k3 = derivative(add(s, k2, dt / 2), af, elevator)
    k4 = derivative(add(s, k3, dt), af, elevator)
    d = [(k1[i] + 2 * k2[i] + 2 * k3[i] + k4[i]) / 6.0 for i in range(6)]
    return add(s, d, dt)
