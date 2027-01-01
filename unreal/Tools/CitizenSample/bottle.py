"""Gwangalli sports flask. The origin is the centre of the right-hand grip, in cm."""
import numpy as np

from prepare import WORK, write_glb


SPOUT = 11.6
GRIP_RADIUS = 2.86


def build_bottle():
    # One section. UV0 wraps the printed band, UV1/2 carry linear tint and roughness.
    sea = (.012,.34,.39,.33)
    dark = (.009,.046,.086,.47)
    shell = (.88,.84,.69,.34)
    rubber = (.96,.18,.028,.56)
    bore = (.004,.008,.012,.72)
    segments = 32
    angle = np.linspace(0,2*np.pi,segments+1)
    c,s = np.cos(angle),np.sin(angle)
    positions,normals,uv,finish,faces = [],[],[],[],[]

    def turn(profile,tint,flutes=0.):
        # Profile runs bottom to top on the outside and back down inside the nozzle.
        for (r,z),(r2,z2) in zip(profile,profile[1:]):
            start = len(positions)
            length = np.hypot(z2-z,r2-r)
            for radius,h in ((r,z),(r2,z2)):
                rr = radius+flutes*(np.arange(segments+1)%2)
                positions.extend(np.column_stack((rr*c,rr*s,np.full_like(c,h))))
                normals.extend(np.column_stack((c*(z2-z),s*(z2-z),np.full_like(c,r-r2)))/length)
                uv.extend(np.column_stack((angle/(2*np.pi),np.full_like(c,(h+10)/22))))
                finish.extend([tint]*(segments+1))
            for k in range(start,start+segments):
                j=k+segments+1
                if r: faces.append((k,k+1,j))
                if r2: faces.append((j,k+1,j+1))

    turn([(0,-9.35),(2.15,-9.35),(2.48,-9.55),(2.83,-9.55),(3.08,-9.31),
          (3.16,-8.98),(3.16,-8.7)],dark)
    turn([(3.16,-8.7),(3.16,-8.48)],rubber)
    turn([(3.16,-8.48),(3.16,-5.0),(3.12,-4.65),(2.93,-4.18),(GRIP_RADIUS,-3.82),
          (GRIP_RADIUS,3.91),(2.96,4.22),(3.16,4.71),(3.16,5.38),
          (3.06,5.76),(2.59,6.32),(2.41,6.65),(2.41,7.12)],sea)
    turn([(2.41,7.12),(2.77,7.12),(2.81,7.24),(2.81,7.46),(2.63,7.51)],dark)
    turn([(2.63,7.51),(2.83,7.57),(2.83,8.62),(2.68,8.76)],shell,.068)
    turn([(2.68,8.76),(2.52,8.91),(1.67,9.03),(1.28,9.42),(1.15,9.54),(.7,9.54)],shell)
    turn([(.7,9.54),(.82,9.65),(.82,10.03),(.68,10.1)],dark)
    turn([(.68,10.1),(.62,10.98),(.83,11.08),(.83,11.44),(.7,SPOUT),(.33,SPOUT)],rubber)
    turn([(.33,SPOUT),(.33,10.8),(0,10.8)],bore)
    # Match prepare.write_glb's +Y-forward authoring coordinates and winding.
    xyz = np.asarray(positions)[:,[1,0,2]]*.01
    normal = np.asarray(normals)[:,[1,0,2]]
    dye = np.asarray(finish)
    channels = np.asarray(uv),dye[:,:2],dye[:,2:]
    write_glb(WORK/"SM_Flask.glb",[(xyz,normal,channels,np.asarray(faces)[:,::-1])],
              [("Flask",sea[:3],sea[3],0.)])
    print("SM_Flask",len(faces),"triangles, 1 section")
