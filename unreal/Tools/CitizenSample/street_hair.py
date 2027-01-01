"""Gaeun's shoulder-length hair, with a swept nape and combed outer fibres."""
import numpy as np
from scipy.interpolate import PchipInterpolator

from motion_mesh import rings, sections, smooth


# Cross-sections at the back of the head, nape, raised collar and shoulder.
# Columns: centre back, front of the side lock, half breadth, centre offset.
PROFILE=PchipInterpolator([112,119,124,129,132,134,136,138,141,144,147,151,154],
    [(-17.96,-13.51,10.77,-.2),(-17.49,-12.76,11.73,-.4),(-17.12,-12.19,12.78,-.6),
     (-16.83,-11.74,13.2,-.69),(-16.38,-11.13,13.65,-.73),(-15.97,-9.65,13.55,-.83),
     (-15.47,-6.72,13.2,-1.02),(-15.07,-3.62,12.1,-1.32),(-14.17,-1.62,9.75,-1.6),
     (-13.14,-1.38,8.36,-1.71),(-11.94,-2.88,7.6,-1.76),(-10.43,-4.42,7.15,-1.74),
     (-9.2,-4.79,6.55,-1.7)])


def guide(u,z,lift):
    back,edge,breadth,mid=PROFILE(z).T
    a=u*np.pi*.5
    c,s=np.cos(a),np.sin(a)
    bow=1-smooth(122,142,z)
    wave=.151*np.cos(24*u+.121*z)+.117*np.sin(15*u-.24*z)+.077*np.cos(41*u-.32*z)
    x=back+(edge-back)*(1-c)-(lift+wave)*c
    # Round the inner turn behind the ear instead of leaving a planar cutout.
    fold=smooth(.854,1.025,abs(u))*smooth(138,143,z)*(1-smooth(147,150,z))
    x+=.56*fold
    y=mid+(breadth+lift+wave)*s+.55*bow*np.sin(6*u+.19*z)
    y-=2.3*fold*s
    return np.column_stack((x,y,z))


def weights(z):
    # Blend the scalp into the neck and then the thorax before reaching the
    # shoulders. A small residual sway is safe in the envelope behind the coat.
    head=smooth(141,147.6,z)
    neck=(1-head)*(.072+.87*smooth(136.6,143,z))
    return {"head":head,"neck_01":neck,"spine_02":1-head-neck}


def temple(mesh):
    # Preserve the close-fitting hairline at the edge of the cap, but remove
    # the original scan below the ears, where it merged with the coat.
    for name,p,n,uv,f in sections():
        if name=="HairFoundation":
            # Fold the cut edge into the cap. It should not form a second
            # set of short, jagged ends above the flowing hair.
            f=f[p[f,2].mean(1)>147.1]
            tuck=1-smooth(146.9,149.85,p[:,2])
            p[:,:2]+=([-4.65,-1.6]-p[:,:2])*.17*tuck[:,None]
            comb=np.column_stack((np.ones(len(p)),np.full(len(p),.79)))
            mesh.add("GaeunHair",p,f,"head",[uv[0],comb],n)
            break
    # Low-profile backing for the space between the hat and the temples.
    a,z,f=rings(np.linspace(146.8,158,18),48)
    depth,width=PchipInterpolator([146.8,148.5,150,151.5,153,155,158],
        [(2.1,4.88),(3.7,6.18),(5.38,7.2),(6.06,7.65),
         (6.86,7.85),(7.1,7.52),(6.86,6.85)])(z).T
    p=np.column_stack((-4.8+depth*np.cos(a),-1.54+width*np.sin(a),z))
    uv=np.column_stack((a*.201,(159-z)/16))
    comb=np.column_stack((np.ones_like(a),np.full_like(a,.71)))
    mesh.add("GaeunHair",p,f,"head",[uv,comb])


def beach_hair(mesh):
    temple(mesh)
    rng=np.random.default_rng(51823)
    # Smooth dark underlayer and two densities of interleaved ribbons. All use
    # a single material. UV1 blends the covered roots into the masked ends.
    for layer,(count,cols,rows) in enumerate(((1,77,31),(61,5,27),(42,3,25))):
        across,t=np.meshgrid(np.linspace(-1,1,cols),np.linspace(0,1,rows))
        index=np.arange(t.size).reshape(t.shape)[:-1,:-1].ravel()
        faces=(index[:,None]+[0,1,cols+1,0,cols+1,cols]).reshape(-1,3)
        across,t=across.ravel(),t.ravel()
        for j in range(count):
            if not layer:
                u=across*.99
                lift=0.
                length=-1.86
                tint=.83
                tile=0
            else:
                center=2*(j+rng.uniform(.17,.83))/count-1
                width=rng.uniform(.031,.054) if layer==1 else rng.uniform(.009,.023)
                curve=rng.uniform(0,6.28)
                flutter=.018*np.sin(5.6*t+curve)+.022*np.sin(2.8*t+2*curve)
                u=center+flutter*t+width*across*(1-.36*smooth(.82,1,t))
                lift=rng.uniform(.17,.46) if layer==1 else rng.uniform(.47,.69)
                lift+=.11*np.sin(6*t+curve)-.12*across**2
                length=rng.uniform(-.74,.56) if layer==1 else rng.uniform(-.56,1.65)
                tint=rng.uniform(.82,1.17)
                tile=rng.integers(0,6) if layer==1 else rng.integers(6,8)
            top=151.3+1.3*u**4
            end=117.6+6.85*u*u+.83*np.sin(7*u+.5)+.41*np.cos(12*u)-length
            end+=.45*np.cos(36*u+.19)*float(layer==0)
            z=top+(end-top)*t
            p=guide(u,z,lift)
            # A shared normal field keeps the highlights continuous across the
            # width of each wisp. The UV tangent runs across the comb direction.
            du=guide(u+.001,z,lift)-guide(u-.001,z,lift)
            dt=guide(u,z-.02,lift)-guide(u,z+.02,lift)
            n=np.cross(du,dt)
            n/=np.maximum(1.e-8,np.linalg.norm(n,axis=1,keepdims=True))
            if not layer:
                uv=np.column_stack((.5+.36*u,.002+.996*t))
                cover=1-smooth(.87,.98,t)
            else:
                uv=np.column_stack(((tile+.5+.488*across)/8,.002+.996*t))
                cover=np.zeros_like(t)
            comb=np.column_stack((cover,np.full_like(t,tint)))
            mesh.add("GaeunHair",p,faces,weights(z),[uv,comb],n)
