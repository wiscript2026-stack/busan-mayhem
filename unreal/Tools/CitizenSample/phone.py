"""Landscape handset with rounded frame, live-view glass and rear optics."""
import numpy as np

from prepare import WORK, write_glb


def build_phone():
    finishes = [
        ("Aluminium",(.24,.30,.32),.28,.78),("Jade",(.062,.17,.174),.33,.18),
        ("Bezel",(.009,.012,.017),.31,.42),("Lens",(.012,.037,.061),.13,.47),
        ("Flash",(.85,.78,.59),.32,.08),("Display",(.015,.015,.015),.27,.15)
    ]
    parts = [[] for _ in finishes]

    def polygon(material,points,out):
        vertices=np.asarray(points)
        if np.dot(np.cross(vertices[1]-vertices[0],vertices[2]-vertices[0]),out)<0:
            vertices=vertices[::-1]
        for j in range(1,len(vertices)-1):
            parts[material].append(vertices[[0,j,j+1]])

    def cover(cx,cy,cz,width,height,radius,layers,material):
        rings=[]
        for depth,inset in layers:
            corners=[]
            for y,z,angle in ((1,1,0),(-1,1,90),(-1,-1,180),(1,-1,270)):
                for t in np.deg2rad(np.linspace(angle,angle+90,11)):
                    corners.append([cx+depth,cy+(width*.5-radius)*y+(radius-inset)*np.cos(t),
                                    cz+(height*.5-radius)*z+(radius-inset)*np.sin(t)])
            rings.append(np.array(corners))
        for sign,ring in ((-1,rings[0]),(1,rings[-1])):
            center=[ring[0,0],cy,cz]
            for a,b in zip(ring,np.roll(ring,-1,axis=0)):
                polygon(material,[center,a,b],[sign,0,0])
        for a,b in zip(rings,rings[1:]):
            for j in range(len(a)):
                k=(j+1)%len(a)
                polygon(material,[a[j],a[k],b[k],b[j]],[0,a[j,1]-cy,a[j,2]-cz])

    def disc(y,z,radius,x,depth,material):
        t=np.arange(48)*np.pi/24
        ring=np.column_stack((np.full(len(t),x+depth),y+radius*np.cos(t),z+radius*np.sin(t)))
        shift=np.array([depth,0,0])
        for a,b in zip(ring,np.roll(ring,-1,axis=0)):
            polygon(material,[[x+depth,y,z],a,b],[1,0,0])
            polygon(material,[a,b,b-shift,a-shift],[0,a[1]-y,a[2]-z])

    cover(0,0,0,15.45,7.42,1.08,[(-.41,.09),(-.33,0),(.32,0),(.4,.09)],0)
    cover(.4,0,0,15.24,7.2,.98,[(0,0),(.048,.028)],1)
    cover(-.415,0,0,15.27,7.24,.98,[(-.05,.02),(0,0)],2)
    cover(-.466,0,0,14.89,6.92,.88,[(-.012,.01),(0,0)],5)
    # A compact central camera bar keeps all three lenses clear in a landscape grip.
    cover(.449,0,2.1,5.84,1.94,.95,[(0,0),(.16,.12)],2)
    for y,z in [(-1.91,2.1),(-.35,2.1),(1.21,2.1)]:
        disc(y,z,.715,.6,.14,0)
        disc(y,z,.652,.74,.078,2)
        disc(y,z,.495,.818,.028,3)
        disc(y,z,.28,.846,.004,2)
        disc(y,z,.157,.85,.006,3)
    disc(2.31,2.1,.26,.608,.05,4)
    cover(.01,3.64,3.71,1.65,.1,.045,[(-.14,0),(.14,0)],0)
    primitives=[]
    for part in parts:
        tris=np.asarray(part)[:,:,[1,0,2]][:,::-1]
        normals=np.cross(tris[:,1]-tris[:,0],tris[:,2]-tris[:,0])
        normals/=np.maximum(1.e-12,np.linalg.norm(normals,axis=1,keepdims=True))
        pos=tris.reshape(-1,3)
        uv=np.column_stack((.5+pos[:,0]/14.89,.5-pos[:,2]/6.92))
        primitives.append((pos*.01,np.repeat(normals,3,axis=0),uv,np.arange(len(pos)).reshape(-1,3)))
    write_glb(WORK/"SM_Phone.glb",primitives,finishes)


if __name__=="__main__":
    build_phone()
