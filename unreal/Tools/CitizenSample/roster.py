"""Assemble playable-world citizen presets. All dimensions in cm, +X forward.

Source modules are baked into one skinned mesh per profile. Keep the handheld
phone out of this mesh: it attaches only during a photo or video action.
"""
import hashlib
import json
import zipfile
from dataclasses import dataclass
from functools import partial
from typing import Callable

import numpy as np
from PIL import Image
from scipy.interpolate import PchipInterpolator

import motion_mesh as base
from motion_mesh import CitizenMesh, rings, smooth, WORK, surface_normals
from motion_rig import SIDES, skeleton
from motion_clips import clips
from prepare import read_scan, scanned_section
from check_motions import verify
from local_portrait import minjun_head
from street_tailoring import photographer, walking_coat

RUNNER = dict(leg=1.105, torso=1.105, arm=1.10, hips=1.20, shoulders=1.245)
# Linear colour, roughness. Negative roughness denotes metal.
INK = (.015,.021,.032,.83)
PETROL = (.042,.161,.183,.81)
OCEAN = (.022,.069,.092,.79)
RIB = (.012,.035,.047,.82)
SAND = (.78,.72,.56,.63)
CITRUS = (.93,.24,.038,.51)
ONYX = (.009,.012,.016,.53)
ALLOY = (.27,.31,.34,-.34)


@dataclass(frozen=True)
class Tracksuit:
    shell: tuple = PETROL
    yoke: tuple = OCEAN
    zip: tuple = CITRUS
    piping: tuple = SAND
    club_badge: bool = False
    collar_inset: float = 0.
    collar_drop: float = 0.


VISITOR_KIT = Tracksuit(collar_drop=3.2)
GWANGALLI_KIT = Tracksuit((.54,.556,.53,.77),(.019,.045,.094,.78),
                          (.035,.205,.49,.54),(.076,.314,.67,.55),True,2.55)
TRIM = dict(Enamel=INK, Grip=ONYX, Webbing=(.029,.026,.021,.7), Stitch=(.35,.24,.11,.7),
            Print=SAND, Alloy=ALLOY, CoatedGlass=(.008,.042,.056,-.17),InnerCuff=(.053,.112,.16,.75))


class Outfit(CitizenMesh):
    """UV0 is cloth space. UV1/2 carry palette and finish across merged sections."""
    def add(self, name, points, faces, weights, channels=None, normals=None):
        if name in TRIM:
            self.panel(points,faces,weights,TRIM[name],points[:,1],points[:,2],normals)
        elif name != "LooseHair":
            super().add(name,points,faces,weights,channels,normals)

    def panel(self, p, f, w, colour, u, v, normals=None):
        swatch = np.broadcast_to(colour,(len(p),4))
        super().add("StreetFabric",p,f,w,[np.column_stack((u,v)),swatch[:,:2],swatch[:,2:]],normals)


def colour_mix(a,b,t):
    return np.asarray(a)+(np.asarray(b)-np.asarray(a))*t[:,None]


def runner_head(mesh):
    # Digital Reality Lab HSR0042-Body-018, CC BY 4.0. Keep only the
    # portrait, natural hair and neck inside the stand collar.
    archive = WORK/"RunnerScan.zip"
    if hashlib.sha256(archive.read_bytes()).hexdigest() != "e6465892644894ddd43ca0205327c33d8f0aee3994a66bfd53f70198e4c4f78f":
        raise ValueError("Expected HSR0042-Body-018-Scan-LOD1.zip")
    p,f,uv,corner=read_scan(archive,True,False)
    x,y,z=p.T*100.
    crop=((z>149)&(abs(x-5)<np.clip(8.7+.6*(z-155),8.7,30))&(y>-13-.6*(z-155).clip(0)))
    keep=crop[f].all(1)
    # The back of the scan flares out below the hairline. Tuck only that
    # open edge inside the visitor's stand collar (centre X=-3.6 cm).
    # Crop in the original coordinates and fit before splitting UV seams.
    forward,lateral,height=y-3.7,x-4.85,z-4.65
    tuck=.42*(1-smooth(-5,0,forward))*(1-smooth(149,159,height))
    p=p.copy()
    p[:,0]-=tuck*lateral/100.
    p[:,1]-=tuck*(forward+3.6)/100.
    n=surface_normals(p,f)
    p,n,uv,f=scanned_section(p,n,uv,f[keep],corner[keep])
    # Map only occupied UV islands into a compact atlas. Keep the full density
    # of the facial texture including padding for anisotropic filtering.
    with zipfile.ZipFile(archive) as src:
        with src.open(next(k for k in src.namelist() if k.endswith("_diffuse.png"))) as stream:
            tex=Image.open(stream).convert("RGB")
    size=128
    cells=tex.width//size
    from scipy.ndimage import label
    from PIL import ImageDraw
    mask=Image.new("1",tex.size)
    draw=ImageDraw.Draw(mask)
    for tri in uv[f]*tex.width:
        draw.polygon(tuple(map(tuple,tri.tolist())),fill=1)
    occupied=np.asarray(mask).reshape(cells,size,cells,size).any((1,3))
    # Pack connected components of the tile mask into rows.
    regions,count=label(occupied,np.ones((3,3)))
    blocks=[]
    for i in range(1,count+1):
        yy,xx=np.nonzero(regions==i)
        lo=np.maximum([0,0],np.array([xx.min(),yy.min()])*size-12)
        hi=np.minimum(tex.size,np.array([xx.max()+1,yy.max()+1])*size+12)
        blocks.append((i,lo,hi))
    width=max(2048,max(hi[0]-lo[0] for i,lo,hi in blocks))
    offsets={}
    x=y=h=0
    for i,lo,hi in sorted(blocks,key=lambda b: b[1][1]-b[2][1]):
        w,b=hi-lo
        if x+w>width:
            x,y,h=0,y+h,0
        offsets[i]=np.array([x,y])
        h=max(h,b)
        x+=w
    atlas=Image.new("RGB",(width,y+h))
    ids=np.minimum((uv*cells).astype(int),cells-1)
    tags=regions[ids[:,1],ids[:,0]]
    assert tags.min()>0 and np.all(np.ptp(tags[f],axis=1)==0)
    pixels=uv*tex.width
    for i,lo,hi in blocks:
        atlas.paste(tex.crop((*lo,*hi)),tuple(offsets[i]))
        pixels[tags==i]+=offsets[i]-lo
    uv=pixels/atlas.size
    atlas.resize((2048,2048), Image.Resampling.LANCZOS).save(WORK/"T_RunnerPortrait.png")
    p=p[:,[1,0,2]]*100.-[3.7,4.85,4.65]
    x,y,z=p.T
    head=smooth(147,153,z)
    # Keep the tucked edge with the jacket during the over-shoulder turn.
    follow=(1-smooth(-5,0,x))*(1-smooth(151,160,z))
    head*=1-follow
    lower=smooth(3,7,x)*(1-smooth(156.8,159.3,z))*smooth(150,153,z)
    neck=smooth(145,149,z)*(1-follow)
    mesh.add("RunnerPortrait",p,f[:,::-1],{"head":head*(1-lower),"jaw":head*lower,
             "neck_01":neck*(1-head),"spine_02":(1-neck)*(1-head)},[uv],n[:,[1,0,2]])


def upper_weights(h):
    lower=smooth(88,102,h)
    upper=smooth(102,121,h)
    return {"pelvis":1-lower,"spine_01":lower*(1-upper),"spine_02":upper}


def windbreaker(mesh,kit=VISITOR_KIT):
    # Curved shell, forward zip placket, vented yoke, ribbed waist and stand collar.
    a,h,f=rings(np.unique(np.r_[np.linspace(83,141,79),83.2,84,87,87.4,88,129,130,130.5,140.4,141.3,141.6]),100)
    c,s=np.cos(a),np.sin(a)
    width,depth=PchipInterpolator([83,85,87,88,90,94,105,117,125,129,132,134,136,140,141.6],
          [(19.7,14.2),(20,15.3),(20.1,15.7),(21.2,16),(21.4,16.5),(20.6,15),(19.8,14.5),
           (21,14.9),(22.6,14.2),(21.9,12.2),(17.4,11.6),(13.1,11.1),(11.5,11.4),
           (11.3,11.7),(10.8,10.9)])(h).T
    # Draw the rim in gradually, keeping the shoulder yoke and zipper aligned.
    inset=kit.collar_inset*smooth(130,141.6,h)
    width-=inset
    depth-=.67*inset
    seam=np.abs((a+np.pi)%(2*np.pi)-np.pi)*depth
    folds=(.39*np.sin(8*a+.19*h)+.18*np.sin(16*a-.16*h)+.28*np.sin(12*a+.13*h))
    folds+=np.exp(-((h-94)/8)**2)*(.31*np.sin(h*1.28+4*s)+.19*np.sin(2.1*h-5*c))
    folds+=.29*np.cos(.67*h+1.3*np.sin(4*a)+a*4)*np.exp(-((h-114)/8)**2)*s*s
    folds*=smooth(85,90,h)*(1-smooth(125,136,h))*smooth(1,5,seam)
    line=h-(120.5+2.5*c+3.6*s*s)
    tuck=.32*np.exp(-((line+.54)/.56)**2)-.12*np.exp(-(line/.28)**2)
    placket=smooth(0,.8,c)*.36*(1-smooth(.45,1.2,seam))
    z=mesh.bones["pelvis"][1][2]+(h-87)*RUNNER["torso"]-3.8*smooth(131,142,h)*np.maximum(c,0)**2
    z-=.42*inset
    # Leave room below the turning jaw. Retain an extra centimetre of
    # height at the nape so the scan's lower edge stays behind the lining.
    z-=kit.collar_drop*smooth(131,141.6,h)*(.68+.32*smooth(-1,-.45,c))
    x=-2*smooth(92,131,h)-1.6*smooth(130,136,h)+(depth+folds+tuck)*c+placket
    y=(width+folds+tuck)*s
    p=np.column_stack((x,y,z))
    tone=colour_mix(kit.shell,kit.yoke,smooth(-.5,.7,line))
    tone=colour_mix(tone,INK,smooth(.75,.94,abs(s)))
    tone[ (h<87.4)|(h>139.95) ]=RIB
    tone[seam<1.06]=INK
    mesh.panel(p,f,upper_weights(h),tone,a*16,h)
    # Sew narrow trims onto the surface in garment space. Using geometry
    # keeps diagonal pocket welts and reflective piping sharp on close-ups.
    from scipy.interpolate import RegularGridInterpolator
    shell=RegularGridInterpolator((np.unique(h),np.unique(a)),p.reshape(-1,101,3))

    def trim(ang,height,radius,colour,offset=.1):
        curve=shell(np.column_stack((height,ang%(2*np.pi))))
        up=np.column_stack((np.cos(ang),np.sin(ang),np.zeros_like(ang)))
        lateral=base.unit(np.cross(up,np.gradient(curve,axis=0)))
        q,j,faces=rings(np.arange(len(ang)),6)
        pts=curve[j]+up[j]*(offset+radius*.52*np.cos(q[:,None]))+lateral[j]*radius*np.sin(q[:,None])
        mesh.panel(pts,faces[:,::-1],upper_weights(height[j]),colour,q,j*.3)

    for sign in [-1,1]:
        arc=sign*np.linspace(.070,1.24,46)
        line_h=120.5+2.5*np.cos(arc)+3.6*np.sin(arc)**2
        trim(arc,line_h-.15,.17,kit.piping)
        t=np.linspace(0,1,24)
        arc=sign*(.466+.28*t)
        trim(arc,93+14*t,.46,INK,.18)
        trim(arc+.028*sign,93+14*t,.098,OCEAN,.19)
        trim(arc[:4],93+14*t[:4],.23,ALLOY,.46)
        trim(arc[:4],92+14*t[:4],.14,kit.zip,.59)
    if kit.club_badge:
        # Sew 부산 into the existing fabric section. Coordinates are in a
        # 6 cm curved patch over the left breast. No extra mesh or decal.
        for x0,y0,x1,y1 in [(0,0,0,1.35),(2.14,0,2.14,1.35),(0,.65,2.14,.65),
                             (0,1.35,2.14,1.35),(-.23,1.98,2.37,1.98),(1.06,1.98,1.06,3.08),
                             (3.86,.02,3.86,.54),(3.86,.51,2.95,1.59),(3.86,.51,4.7,1.48),
                             (5.16,0,5.16,2.18),(5.16,.97,5.83,.97),
                             (3.36,2.03,3.36,2.85),(3.36,2.85,5.32,2.85)]:
            t=np.linspace(0,1,5)
            trim(-.31-.056*(x0+(x1-x0)*t),121.1-y0-(y1-y0)*t,.135,kit.yoke,.12)
        t=np.linspace(0,1,32)
        trim(-.30-.34*t,117.12+.15*np.sin(t*4*np.pi),.101,kit.zip,.13)
    else:
        for i in range(3):
            t=np.linspace(0,1,7)
            trim(-.44-.058*i-.05*t,118.5+t*(1.2+i*.56),.205,SAND if i else CITRUS,.12)
    # Small dimensional trim follows the exact skinned front and side panels.
    for offset,colour,w,lo,hi in [(0,kit.zip,.16,84,141.3),(.57,INK,.105,84,141.3),
                                   (-.57,INK,.105,84,141.3),(0,ALLOY,.38,135,138.1)]:
        angles,levels,faces=rings(np.linspace(lo,hi,60 if hi-lo>5 else 4),7)
        strip=a==0
        front=np.interp(levels,h[strip],x[strip])
        zp=np.interp(levels,h[strip],z[strip])
        q=np.column_stack((front+.09+w*np.cos(angles),offset+w*np.sin(angles),zp))
        mesh.panel(q,faces,upper_weights(levels),colour,angles,levels)
    # Inward collar return, so the lining remains visible when viewed from above.
    last=p[-101:]
    if kit.collar_inset:
        # Rounded binding with a vertical return inside the stand collar.
        delta=np.column_stack((np.cos(a[-101:]),np.sin(a[-101:]),np.zeros(101)))
        inside=np.stack([last-width*delta+[0,0,drop] for width,drop in
                         [(0,0),(.15,.13),(.39,.1),(.51,-.09),(.62,-1.9),(1.15,-5.4)]])
    else:
        t=np.array([0,.1,.9,1])[:,None,None]
        inside=last[None,:,:]*(1-t)+(last*[.42,.46,1]+[-1,0,-6])[None,:,:]*t
    a,v,f=rings(np.arange(len(inside)),100)
    mesh.panel(inside.reshape(-1,3),f,"spine_02",RIB,a*12,v)


def sports_sleeve(mesh,suffix,side,kit=VISITOR_KIT):
    a,h,f=rings(np.unique(np.r_[np.linspace(74,109,49),74.4,75,78.8,79.1,79.55,109+np.linspace(0,1,29)*23]),44)
    c,s=np.cos(a),side*np.sin(a)
    d=mesh.bones["upperarm_"+suffix][1]
    z=d[2]-(128-np.minimum(h,109))*RUNNER["arm"]
    r=np.interp(h,[74,74.4,75,78.8,79.55,82,95,105,109],[2.3,3.9,4.05,4.2,5.65,5.91,6.62,7,7.44])
    r+=smooth(78,80,h)*(.19*np.sin(5*a+.14*h)+.14*np.sin(9*a-.09*h)+
                       .48*np.exp(-((h-99)/9)**2)*np.sin(1.43*h+2.81*c))
    start=np.column_stack((-2+r*c,abs(d[1])+r*s,z))
    t=np.clip((h-109)/23,0,1)[:,None]
    first=np.column_stack((-2.3+8.4*c,abs(d[1])+7.55*s,d[2]-10.8+5.3*s))
    second=np.column_stack((-3.2+11.1*c,abs(d[1])+.4+6.2*s,d[2]+.9+5.25*s))
    end=np.column_stack((-3+7.1*c,11.4-4.6*s,d[2]-4.5+11.25*s))
    p=(1-t)**3*start+3*t*(1-t)**2*first+3*t*t*(1-t)*second+t**3*end
    ripple=(.24*np.cos(.94*p[:,2]+1.28*c)+.12*np.cos(1.68*p[:,2]-3*s))*np.exp(-((p[:,2]-d[2]+12)/7)**2)
    p[:,0]+=c*ripple
    p[:,1]+=s*ripple
    p[:,1]*=side
    t=t.ravel()
    elbow=1-smooth(93,107,h)
    fixed=smooth(.42,1,t)
    clav=(1-fixed)*smooth(.04,.8,t)*.78
    w={"spine_02":fixed,"clavicle_"+suffix:clav,"upperarm_"+suffix:1-fixed-clav-elbow,"lowerarm_"+suffix:elbow}
    tone=colour_mix(kit.shell,kit.yoke,smooth(110,112,h))
    tone[(h<79)|(s<-.76)]=RIB
    tone[(s>.95)&(h>80)]=INK
    tone[(s>.995)&(h>80)]=kit.zip if kit.club_badge else (.34,.095,.025,.7)
    tone[(h>103)&(h<104.5)]=kit.yoke
    mesh.panel(p,f,w,tone,a*7,h)

def tights(mesh,suffix,side,kit=VISITOR_KIT):
    a,h,f=rings(np.linspace(9,90,78),42)
    s,c=side*np.sin(a),np.cos(a)
    r=PchipInterpolator([9,12,16,21,33,44,47,54,64,77,86,90],
        [4.35,4.85,4.6,5,7.18,6.19,6.48,7.3,8.4,9.5,10,9.5])(h)
    r+=np.exp(-((h-45)/7)**2)*.25*np.cos(h*1.82+2.8*c)+.11*np.sin(h*.27+a*6)
    taper=smooth(71,89,h)
    y=mesh.bones["thigh_"+suffix][1][1]*(1-.35*taper)+r*np.sin(a)*(1-.17*taper)
    p=np.column_stack(((r+.72+2*smooth(58,79,h)-1.55*taper)*c-.96*np.exp(-((h-33)/8)**2),y,8+(h-8)*RUNNER["leg"]))
    thigh=smooth(41,53,h)
    waist=smooth(76,90,h)
    tone=colour_mix(INK,RIB,smooth(.67,.95,s))
    tone[(s>.995)&(h>26)&(h<60)]=(.106,.207,.224,.52)
    tone[(s>.52)&(h>18)&(h<19.5)]=SAND
    tone[(s>.52)&(h>20.45)&(h<21.7)]=kit.zip if kit.club_badge else PETROL
    mesh.panel(p,f,{"thigh_"+suffix:thigh-waist,"calf_"+suffix:1-thigh,"pelvis":waist},tone,a*8,h)


def trainer(mesh,suffix,side,kit=VISITOR_KIT):
    # Sculpted sole, toe rocker, stacked foam and a contrasting heel counter.
    profile=np.array([[.05,4,4.01,.01],[.07,-7.6,18.8,5.18],[.48,-8,19.45,5.48],
        [1,-8.15,19.55,5.66],[1.23,-8,19.45,5.57],[1.45,-8.18,19.53,5.68],
        [2.48,-8.3,19.43,5.6],[3.17,-8.18,19.21,5.51],[3.45,-7.8,18.85,5.43],
        [3.66,-7.4,18.45,5.31],[4.65,-7.13,18.06,5.25],[5.35,-7.0,17.4,5.13],
        [6,-6.95,15.7,5.01],[6.48,-6.8,13.1,4.98],[7.4,-6.75,10.65,4.98],
        [8.1,-6.66,9.11,4.97],[9,-6.6,7.7,4.94],[10,-6.54,6.9,4.91],
        [11,-6.41,6.01,4.9],[11.46,-6.12,5.7,4.82],[11.55,-5.4,5.54,4.7],[10.1,-3,3,3]])
    a,i,f=rings(np.arange(len(profile)),48)
    z,back,front,width=profile[i].T
    c,s=np.cos(a),np.sin(a)
    x=.5*(front+back+(front-back)*np.sign(c)*abs(c)**.77)
    centre=mesh.bones["foot_"+suffix][1][1]
    y=centre+width*np.sign(s)*abs(s)**.72
    z+=1.5*smooth(12,20,x)+.47*smooth(4,8,-x)
    tone=colour_mix(kit.yoke,INK,smooth(3,12,x))
    tone[x< -4]=kit.zip
    tone[(i>=3)&(i<=8)]=SAND
    tone[i<3]=ONYX
    tone[(i>=9)&(i<=17)&(abs(x-.87*z+2)<1.4)]=SAND
    tone[i>=18]=RIB
    def add(p,f,colour,u,v):
        toe=smooth(9,16,p[:,0])
        mesh.panel(p,f,{"ball_"+suffix:toe,"foot_"+suffix:1-toe},colour,u,v)
    add(np.column_stack((x,y,z)),f,tone,a*8,z)
    for j in range(5):
        a,t,f=rings(np.linspace(0,1,9),6)
        k=13+j
        q=profile[k,2]*(1-t)+profile[k+1,2]*t+.25+.12*np.cos(a)
        v=profile[k,0]*(1-t)+profile[k+1,0]*t+.27+.15*np.sin(a)
        add(np.column_stack((q,centre+(-1)**j*2.25*(2*t-1),v)),f,SAND,a,t)


@dataclass(frozen=True)
class CitizenKit:
    """Compatible parts are chosen at build time, not spawned as extra actors.

    Hair/head and fixed equipment share the portrait's authored fit. Handheld
    props use the common phone joint. Per-side parts receive (mesh, suffix, sign).
    """
    proportions: dict
    portrait: Callable
    outer: Callable
    trousers: Callable
    sleeves: Callable
    footwear: Callable
    hands: Callable = partial(base.hand,subdivisions=1)


KITS = {
    "Minjun": CitizenKit(RUNNER,minjun_head,partial(windbreaker,kit=GWANGALLI_KIT),
                         partial(tights,kit=GWANGALLI_KIT),partial(sports_sleeve,kit=GWANGALLI_KIT),
                         partial(trainer,kit=GWANGALLI_KIT)),
    "Runner": CitizenKit(RUNNER,runner_head,windbreaker,tights,sports_sleeve,trainer),
    "Gaeun": CitizenKit({},photographer,walking_coat,partial(base.leggings,compact=True),
                        partial(base.coat_arm,compact=True),base.boot),
}


def assemble(name):
    kit=KITS[name]
    bones=skeleton(**kit.proportions)
    mesh=Outfit(bones)
    kit.portrait(mesh)
    kit.outer(mesh)
    for suffix,side in SIDES:
        for module in (kit.trousers,kit.sleeves,kit.footwear,kit.hands):
            module(mesh,suffix,side)
    for slot,chunks in mesh.parts.items():
        print(slot,sum(len(chunk[-1]) for chunk in chunks))
        for p,n,uv,joints,weights,f in chunks:
            assert np.isfinite(p).all() and np.isfinite(uv).all() and np.allclose(weights.sum(1),1.)
    actions=dict(clips(bones))
    verify(bones,actions)
    mesh.write("SK_"+name)
    (WORK/(name+"Clips.json")).write_text(json.dumps(actions,separators=(",",":")),encoding="utf-8")


if __name__=="__main__":
    import sys
    for name in sys.argv[1:] or KITS:
        assemble(name)
