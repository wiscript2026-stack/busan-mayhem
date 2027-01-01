"""Photographer's fitted street outfit. UE centimetres, +X forward."""
import numpy as np
from scipy.interpolate import PchipInterpolator

from motion_mesh import body, coat, fabric, rings, smooth, surface_normals, torso_weights, unit
from street_hair import beach_hair


def photographer(mesh):
    body(mesh,hair=False,portrait_only=True,strap_fit=strap_fit)
    throat(mesh)
    beach_hair(mesh)


def strap_fit(p):
    # Re-seat both the webbing and the two rows of stitching on the new
    # shoulder. The camera and buckle are left where the animator put them.
    x,y,z=p.T
    drop=2.91*smooth(129,139.6,z)
    forward=smooth(-5.4,-.8,x)
    pull=np.interp(z,[111,117,124,129,133,136,139.5],[0,.37,.64,1.04,1.94,2.02,.22])
    h=np.clip(z-drop,113,136.25)
    v=y*(1-.024*smooth(129,139,z))
    # The strap spans both rolls. Offset across its width to keep the far
    # edge in contact too. Heights in this fit are measured after lowering it.
    heights=[113,119,124,127,129,131,132,133,134,135,136.25]
    center=PchipInterpolator(heights,[-.41,-.53,-.68,-.24,.04,.77,1.39,1.86,1.84,.67,.06])(h)
    tilt=PchipInterpolator(heights,[0,-.21,-.26,-.17,-.05,-.07,-.32,-.49,-.58,-.39,0])(h)
    # The two straps are mirrored on the scan, but their original rolls
    # face opposite ways. Undo the twist before fitting the right shoulder.
    center+=np.where(v>0,PchipInterpolator(heights,[0,.14,.69,.65,.87,1.05,.98,.75,.74,.98,.1])(h),0)
    tilt=np.where(v>0,PchipInterpolator(heights,[0,-.41,-.79,-.74,-.72,-.56,-.4,-.31,-.35,-.37,0])(h),tilt)
    y0=np.interp(h,[113,120,125,132,134,136],[8.34,9.16,9.46,9.46,9.32,8.68])
    offset=center+tilt*(abs(v)-y0)
    return np.column_stack((x+(offset-pull)*forward*smooth(104,115,z),v,z-drop))


def throat(mesh):
    # One continuous neck underneath the jaw. Sample a clean strip of the
    # existing skin atlas, keeping all scan edges inside the new surface.
    a,z,f=rings(np.linspace(127,149.2,46),60)
    c,s=np.cos(a),np.sin(a)
    front,back,width=PchipInterpolator(
        [127,131,133,135,137,139,141,142,143.5,145.7,147.1,149.2],
        [(3.2,-12.1,8.8),(1,-11.9,6.65),(.12,-11.6,5.61),
         (-.85,-11.27,5.19),(-1.24,-10.89,5.02),(-.91,-10.57,4.92),
         (-.57,-10.82,4.99),(-.21,-10.87,5.04),(.29,-11.1,5.15),
         (.77,-11.34,5.47),(.67,-10.98,5.94),(-1.44,-9.5,5.36)])(z).T
    y=width*s-1.65*smooth(128,137,z)
    x=.5*(front+back+(front-back)*c)
    x+=.115*np.cos(6*a+.29*z)*np.exp(-((z-135)/4)**2)
    p=np.column_stack((x,y,z))
    uv=np.column_stack((.363+.00215*(np.minimum(z,145.5)-127),.231-.0064*s))
    normals=surface_normals(p,f)
    normals[::61]=normals[60::61]=unit(normals[::61]+normals[60::61])
    mesh.add("RestoredSkin",p,f,torso_weights(p),[uv],normals)


# Horizontal landmarks shared by the coat shell, facing and knit. Roll the
# front panels in towards the sternum; the rear stays broad over the scapulae.
SECTION=PchipInterpolator([86,96,103,110,117,123,128,131,133,135,136],
    [(19.6,15.9,-15.8),(17,14.4,-14.85),(16,13.65,-14.73),(16,12.65,-15.04),
     (16.75,10.98,-14.82),(17.12,8.56,-14.46),(17.,5.95,-13.64),
     (16.4,4.14,-12.94),(15.4,2.70,-12.2),(12.55,1.1,-11.25),(9.55,-.13,-10.85)],
     extrapolate=False)


def section(z):
    return SECTION(np.clip(z,86,136)).T


def jacket_front(y,z):
    width,front,back=section(z)
    ct=np.sqrt(np.maximum(.01,1-(y/width)**2))
    return .5*(front+back+(front-back)*ct)


def shoulder_shell(a,z,x,y):
    width,front,back=section(z)
    c,s=np.cos(a),np.sin(a)
    blend=smooth(89,99,z)
    ease=.16*np.sin(7*a+.077*z)+.08*np.cos(11*a-.14*z)
    u=width*s
    # Recess the front beneath the sweater and raised lapels.
    inside=(1-smooth(4.65,11.2,abs(u)))*smooth(.12,.61,c)*smooth(107,119,z)
    q=.5*(front+back+(front-back)*c)+ease*c-(2.41+2.9*smooth(126,135,z))*inside
    return x*(1-blend)+q*blend,y*(1-blend)+(u+ease*s)*blend


def knit(mesh):
    # Roll the last rows of the crew neck back into the sweater. The ribs
    # follow the same cross section, including the asymmetric shoulder area.
    levels=np.r_[np.linspace(107,133.4,26),133.7,133.85,134,134.22,134.4,135.3,
                 135.7,135.94,136.02,136.05,136.01,135.77,135.28]
    edge=np.r_[np.zeros(26),0,.05,.18,.27,.25,.21,.20,.15,.045,-.13,-.32,-.57,-1.47]
    a,j,f=rings(np.arange(len(levels)),144)
    z=levels[j]
    c,s=np.cos(a),np.sin(a)
    ease=smooth(125,135,z)
    width=np.interp(z,[107,118,124,130,134,136.1],[8,11.85,11.,8.95,6.81,6.45])
    y=width*s-ease*1.38
    height=z-3.7*ease*np.maximum(c,0)**2
    face=jacket_front(y,height)
    x=face-1.20-.49*ease
    x=x*smooth(.03,.71,c)+(-5.4+(5.9+1.2*(1-ease))*c)*(1-smooth(.03,.71,c))
    x+=.075*np.cos(6*a+.19*z)
    band=smooth(133.72,134.17,z)
    rib=np.cos(a*72)*band
    turn=edge[j]+.029*rib
    p=np.column_stack((x+turn*c,y+turn*s,height))
    col=np.broadcast_to((.061,.109,.141,.82),(len(z),4)).copy()
    col[:,:3]*=(1+band*.11+.076*rib)[:,None]
    mesh.panel(p,f,torso_weights(p),col,a*7,z)


def lapel(mesh,side):
    # Loft the turned-back front with a rounded outer welt, an inner fold,
    # and a stitched facing. Follow the existing leather strap at the shoulder.
    zrow=np.linspace(99,137.4,66)
    cross=np.array([-.08,-.037,0,.02,.048,.081,.14,.22,.32,.45,.59,.72,.84,.9,.945,.98,1,1.024,1.035])
    t,z=np.meshgrid(cross,zrow)
    t,z=t.ravel(),z.ravel()
    ix=np.arange(t.size).reshape(len(zrow),-1)[:-1,:-1].ravel()
    n=len(cross)
    f=(ix[:,None]+[0,1,n+1,0,n+1,n]).reshape(-1,3)
    if side<0:
        f=f[:,::-1]
    stations=[99,104,111,117,124,130,133,135,137.4]
    inner=PchipInterpolator(stations,[-3.1,-2.4,-.45,1.50,3.97,5.75,6.12,6.4,6.7])(z)
    outside=PchipInterpolator(stations,[.25,2.92,6.07,9.7,12.22,12.19,11.04,10.34,9.77])(z)
    y=side*(inner+(outside-inner)*t)-1.1*smooth(124,138,z)
    start=smooth(99,108,z)
    end=smooth(133.6,137.4,z)
    rise=np.interp(t,cross,[-2.4,-.36,.16,.42,.65,.76,.89,.93,.87,.78,.63,.51,.44,.41,.36,.26,.1,-.28,-1.15])
    roll=(.81+.36*smooth(110,125,z))*rise
    overlap=(.8 if side>0 else .0)*(1-smooth(110,119,z))
    x=jacket_front(y,z)+roll+overlap-1.62*(1-start)-.98*end
    x+=.35*np.sin(np.pi*t)*smooth(111,119,z)
    x+=.56*smooth(122,134,z)*smooth(.27,.81,t)
    x-=.54*(1-smooth(.05,.4,t))*smooth(115,122,z)
    # Tuck the top and lower ends into the body instead of leaving open cuts.
    x-=end*(.87+1.44*t)
    z+=.64*t*smooth(116,126,z)-1.71*t*end
    p=np.column_stack((x,y,z))
    seam=(1-t)*(outside-inner)-.38
    fabric(mesh,p,f,torso_weights(p),t*7,z,seam,facing=.68,stitching=.56)


def walking_coat(mesh):
    coat(mesh,compact=True,upper=shoulder_shell)
    knit(mesh)
    for side in (-1,1):
        lapel(mesh,side)
