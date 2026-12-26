"""Bake joint folds, short nails and a fine skin surface into the posed hand's UV layout."""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import distance_transform_edt, gaussian_filter

from grasp import subdivide, unit


def smooth(a,b,x):
    t=np.clip((x-a)/(b-a),0,1)
    return t*t*(3-2*t)


def bake_hand_detail(path):
    size=1024
    with np.load(Path(__file__).parent/"HandSource/RightHand.npz") as source:
        p,quads=subdivide(source["points"].astype(float),source["quads"].astype(int))
        uv,charts=subdivide(source["uv"].astype(float),source["uvquads"].astype(int))
        joints=source["joints"]
    order=[0,1,2,0,2,3]
    tri=p[quads[:,order].reshape(-1,3)]
    tex=uv[charts[:,order].reshape(-1,3)]
    ids=Image.new("I",(size,size),-1)
    draw=ImageDraw.Draw(ids)
    for i,corners in enumerate(tex*size-.5):
        draw.polygon([tuple(x) for x in corners],fill=i)
    owners=np.asarray(ids)
    row,col=np.nonzero(owners>=0)
    f=owners[row,col]
    e,h=tex[:,1]-tex[:,0],tex[:,2]-tex[:,0]
    det=e[:,0]*h[:,1]-e[:,1]*h[:,0]
    det=np.where(abs(det)>1.e-10,det,1.e-10)
    delta=(np.column_stack((col,row))+.5)/size-tex[f,0]
    b=(delta[:,0]*h[f,1]-delta[:,1]*h[f,0])/det[f]
    c=(e[f,0]*delta[:,1]-e[f,1]*delta[:,0])/det[f]
    xyz=tri[f,0]+b[:,None]*(tri[f,1]-tri[f,0])+c[:,None]*(tri[f,2]-tri[f,0])
    normal=unit(np.cross(tri[:,1]-tri[:,0],tri[:,2]-tri[:,0]))[f]
    rough=np.full(len(f),.525)
    height=np.zeros(len(f))
    nails=np.zeros(len(f))
    crease=np.zeros(len(f))
    x,y,z=xyz.T
    # Physical lengths here are in mm. Fade laterally: skin folds stop well
    # before the side of a finger and change direction with the joint.
    for i,chain in enumerate(joints):
        transverse=np.array([1.,0.,0.]) if i else unit(np.array([.78,.58,-.23]))
        for j in (0,1,2):
            forward=unit(chain[min(3,j+1)]-chain[max(0,j-1)])
            side=unit(transverse-forward*(transverse@forward))
            dorsal=unit(np.cross(forward,side))
            delta=xyz-chain[j]
            u,v=delta@side,delta@forward
            radial=np.linalg.norm(delta-v[:,None]*forward,axis=1)
            width=(7.2 if j==0 else 5.0)*(1.12 if i==0 else .84 if i==4 else 1.)
            lateral=np.exp(-(abs(u)/(width+.01))**3)*smooth(14.,8.5,radial)
            facing=normal@dorsal
            curve=v-.035*u*u+.18*np.sin(u*.63+i)+(.11-.036*i)*u
            on_back=smooth(.13,.73,facing)
            on_pad=smooth(.15,.74,-facing)
            central=np.exp(-.5*(curve/.38)**2)
            second=np.exp(-.5*((curve+1.55+.23*np.cos(u*.5))/.34)**2)
            broken=.55+.45*np.cos(u*.36+i*.8)**2
            line=lateral*(on_back*(central+.52*second)*broken+on_pad*.72*np.exp(-.5*((v+1.9-.053*u*u)/.44)**2))
            crease=np.maximum(crease,line)
            height-=line*(.085 if j else .069)
        # A short nail plate follows the distal phalanx. The underlying atlas
        # supplies its bed and free-edge colour; the mask controls surface response.
        fwd=unit(chain[3]-chain[2])
        side=unit(transverse-fwd*(transverse@fwd))
        dorsal=unit(np.cross(fwd,side))
        if i==0:
            # The right thumbnail faces outward on the radial side in the rest cage.
            nail_axis=np.array([.85,.04,-.53])
            dorsal=unit(nail_axis-fwd*(nail_axis@fwd))
            side=unit(np.cross(dorsal,fwd))
        offset=xyz-chain[2]
        length=np.linalg.norm(chain[3]-chain[2])
        u,v=offset@side,offset@fwd
        radius=(5.5,4.8,5.0,4.6,3.8)[i]
        extent=((abs(u)/radius)**3+(abs(v-length*.70)/(length*.305))**3)**(1/3)
        nail=smooth(1.12,.92,extent)*smooth(.18,.68,normal@dorsal)*smooth(2.,4.4,offset@dorsal)
        nails=np.maximum(nails,nail)
        height+=nail*.062
    # Sparse fine relief modulates specular light. Fine pores disappear at distance through normal mipmaps.
    random=np.random.default_rng(171)
    noise=random.normal(size=(size,size))
    pores=gaussian_filter(noise,.76)
    pores/=pores.std()
    height+=.020*pores[row,col]*(1-.92*nails)
    rough+=.021*pores[row,col]-.205*nails+.027*crease
    height_img=np.zeros((size,size))
    height_img[row,col]=height
    near=distance_transform_edt(owners<0,return_distances=False,return_indices=True)
    height_img=height_img[tuple(near)]
    dy,dx=np.gradient(height_img)
    # Convert atlas gradients to physical slopes in the tangent frame. V increases down the atlas.
    p1,p2=tri[:,1]-tri[:,0],tri[:,2]-tri[:,0]
    du=(p1*h[:,1,None]-p2*e[:,1,None])/det[:,None]
    dv=(p2*e[:,0,None]-p1*h[:,0,None])/det[:,None]
    sx=-dx[row,col]*size/np.linalg.norm(du[f],axis=1).clip(10)
    sy=dy[row,col]*size/np.linalg.norm(dv[f],axis=1).clip(10)
    rgba=np.empty((size,size,4),np.uint8)
    rgba[row,col]=(np.column_stack((.5+.5*sx.clip(-.38,.38),.5+.5*sy.clip(-.38,.38),
                                    rough.clip(.25,.65),np.clip(crease*.75+nails*.18,0,1)))*255+.5).astype(np.uint8)
    Image.fromarray(rgba[tuple(near)]).save(path)
