"""The rainbow's brightness profile for game/scripts/reach/rainbow.gd (PROFILE).

Prints 128 linear RGB triples, the bow's colour every half degree from the
point opposite the sun (0.25 to 63.75 degrees), normalised to its peak.

    python3 art/godot/rainbow_profile.py [sun's angular radius, degrees]

Default 3.18: the Lantern (600 m) seen from Verdance (10 800 m). Our Sun is
0.27. Water's refractive index is measured (20 C); each wavelength's bow
is the minimum-deviation caustic after one internal reflection (primary)
or two (secondary, at 43%), brightness 1/sqrt(depth inside the bow) easing
over 6 degrees, coloured by the CIE 1931 matching curves (the Wyman, Sloan
and Shirley fit) into linear sRGB, and smeared over the sun's disc.
"""
import math
import sys

WATER = [(405, 1.3428), (436, 1.3403), (480, 1.3374), (510, 1.3360), (546, 1.3345),
         (589, 1.3330), (633, 1.3317), (656, 1.3311), (700, 1.3301)]


def radius(m, k):
    ci = math.sqrt((m * m - 1) / (k * (k + 2)))
    i = math.acos(ci)
    r = math.asin(math.sin(i) / m)
    d = k * 180 + 2 * math.degrees(i) - 2 * (k + 1) * math.degrees(r)
    return abs(180 - d) if k == 1 else d - 180


P = [(l, radius(m, 1)) for l, m in WATER]
S = [(l, radius(m, 2)) for l, m in WATER]
def xyz(l):  # Wyman, Sloan, Shirley 2013 multi-lobe fit of CIE 1931
    def g(x,m,s1,s2): s=s1 if x<m else s2; return math.exp(-0.5*((x-m)/s)**2)
    X=1.056*g(l,599.8,37.9,31.0)+0.362*g(l,442.0,16.0,26.7)-0.065*g(l,501.1,20.4,26.2)
    Y=0.821*g(l,568.8,46.9,40.5)+0.286*g(l,530.9,16.3,31.1)
    Z=1.217*g(l,437.0,11.8,36.0)+0.681*g(l,459.0,26.0,13.8)
    return X,Y,Z
def rgb(X,Y,Z):
    return (3.2406*X-1.5372*Y-0.4986*Z, -0.9689*X+1.8758*Y+0.0415*Z, 0.0557*X-0.2040*Y+1.0570*Z)
def prof(x):  # x = degrees inside the bow (positive), geometric caustic 1/sqrt, softened
    return 1/math.sqrt(x+0.08)*math.exp(-x/6) if x>0 else 0.0
def disk(rho,n=41):
    out=[]
    for i in range(n):
        u=-rho+2*rho*(i+0.5)/n
        out.append((u, math.sqrt(max(rho*rho-u*u,0))))
    s=sum(w for _,w in out); return [(u,w/s) for u,w in out]
def col(th,rho):
    D=disk(rho); c=[0,0,0]
    for tab,sec,amp in ((P,False,1.0),(S,True,0.43)):
        for l,r0 in tab:
            X,Y,Z=xyz(l); C=rgb(X,Y,Z)
            I=0
            for u,w in D:
                x=(r0-(th+u)) if not sec else ((th+u)-r0)
                I+=w*prof(x)
            for k in range(3): c[k]+=C[k]*I*amp/len(tab)
    return c


if __name__ == "__main__":
    rho = float(sys.argv[1]) if len(sys.argv) > 1 else 3.18
    vals = [col(i * 0.5 + 0.25, rho) for i in range(128)]
    top = max(max(v) for v in vals)
    flat = ["%.3f" % (max(x, 0) / top) for v in vals for x in v]
    for i in range(0, len(flat), 24):
        print("\t" + ", ".join(flat[i:i + 24]) + ",")
