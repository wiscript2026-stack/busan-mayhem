"""Original palm-sized mirrorless camera, grooved lens, mounting lugs and woven sling.

Coordinates are metres in the scan frame. The strap samples the surface of this
specific coat at both edges, so the webbing follows the lapels and shoulder seams.
"""
import numpy as np
from scipy.ndimage import gaussian_filter1d, maximum_filter1d


def camera_mesh(pos, body_faces, coat_faces):
    materials = [
        ("Enamel", (.028, .036, .040), .32, .68),
        ("Grip", (.016, .018, .018), .72, .03),
        ("Alloy", (.32, .34, .35), .31, .86),
        ("CoatedGlass", (.012, .073, .081), .105, .63),
        ("Webbing", (.030, .039, .041), .86, 0),
        ("Stitch", (.16, .13, .09), .83, 0),
        ("Print", (.72, .69, .60), .46, .06),
    ]
    parts = [[] for _ in materials]
    origin = np.array([.004, .184, 1.005])
    tilt = np.deg2rad(-6)
    basis = np.array([[np.cos(tilt), 0, -np.sin(tilt)], [0, 1, 0],
                      [np.sin(tilt), 0, np.cos(tilt)]])

    def world(points):
        return np.asarray(points) @ basis.T + origin

    def polygon(mat, points, outward, local=True):
        p = np.asarray(points, dtype=float)
        if np.dot(np.cross(p[1] - p[0], p[2] - p[0]), outward) < 0:
            p = p[::-1]
        if local:
            p = world(p)
        for j in range(1, len(p) - 1):
            parts[mat].append([p[0], p[j], p[j+1]])

    def case(center, width, depth, height, radius, mat):
        x, y, z = center
        outline = []
        for sx, sz, angle in ((1,1,0),(-1,1,90),(-1,-1,180),(1,-1,270)):
            for a in np.radians(np.linspace(angle, angle + 90, 5)):
                outline.append((x + sx*(width/2-radius) + radius*np.cos(a),
                                z + sz*(height/2-radius) + radius*np.sin(a)))
        loops = []
        for offset, shrink in ((-depth/2,.95),(-depth/2+.0015,1),(depth/2-.0015,1),(depth/2,.95)):
            loops.append(np.array([(x+(a-x)*shrink,y+offset,z+(b-z)*shrink) for a,b in outline]))
        polygon(mat, loops[0], (0,-1,0))
        polygon(mat, loops[-1], (0,1,0))
        for a, b in zip(loops,loops[1:]):
            for i in range(len(a)):
                j=(i+1)%len(a)
                p=[a[i],a[j],b[j],b[i]]
                polygon(mat,p,np.mean(p,axis=0)-center)

    def disc(center, rings, axis="y", n=72):
        x,y,z = center
        sections = []
        for level, radius, material in rings:
            t = np.arange(n)*2*np.pi/n
            if axis=="y":
                ring=np.column_stack((x+radius*np.cos(t), np.full(n,y+level), z+radius*np.sin(t)))
            else:
                ring=np.column_stack((x+radius*np.cos(t), y+radius*np.sin(t), np.full(n,z+level)))
            sections.append(ring)
        for k,(a,b) in enumerate(zip(sections,sections[1:])):
            for i in range(n):
                j=(i+1)%n
                p=[a[i],a[j],b[j],b[i]]
                out=np.mean(p,axis=0)-center
                polygon(rings[k+1][2], p, out)
        outward=(0,1,0) if axis=="y" else (0,0,1)
        polygon(rings[-1][2], sections[-1], outward)

    case([0,0,0], .118,.034,.074,.007,0)
    case([.042,.015,-.003],.030,.022,.068,.007,1)
    case([0,0,.030],.117,.035,.013,.003,2)
    case([-.017,0,.041],.031,.029,.014,.004,0)
    case([-.041,.018,.020],.0165,.0038,.009,.002,3)
    disc([-.010,.015,-.002],[(0,.025,2),(.004,.026,2),(.006,.024,0),
        (.015,.021,0),(.018,.023,2),(.032,.023,1),(.035,.022,0),
        (.037,.020,0),(.0374,.016,2),(.036,.015,0),(.035,.0138,3),(.0362,.006,3)], n=88)
    for i in range(76):
        a=i*2*np.pi/76
        ca,sa=np.cos(a),np.sin(a)
        cx,cz=-.010+.0233*ca,-.002+.0233*sa
        p=[(cx+.00036*sa,y,cz-.00036*ca) for y in (.034,.046)]
        polygon(0,[p[0],p[1],(cx-.00036*sa,.046,cz+.00036*ca),
                   (cx-.00036*sa,.034,cz+.00036*ca)],(ca,0,sa))
    disc([.032,-.001,.036],[(0,.0093,2),(.003,.010,0),(.007,.009,0)],"z",48)
    disc([.049,.007,.037],[(0,.0042,0),(.0028,.0042,2),(.0038,.0035,2)],"z",32)
    for theta in np.linspace(0, 2*np.pi, 13, endpoint=False):
        line=np.array([np.cos(theta),0,np.sin(theta)])
        center=np.array([-.010,.0525,-.002])
        side=np.array([-line[2],0,line[0]])*.00022
        p=center+line*.0183
        polygon(6,[p-side,p+side,p+side+line*.0011,p-side+line*.0011],(0,1,0))
    for x in (-.051,.052):
        disc([x,.015,-.027],[(0,.0018,0),(.003,.0017,2)],n=20)
        case([x,.0181,-.027],.0023,.00035,.00043,.00012,0)
    strokes = {
        "B":[[(0,0),(0,1),(.65,1),(1,.8),(.65,.54),(0,.54)],[(.65,.54),(1,.32),(.83,0),(0,0)]],
        "A":[[(0,0),(.48,1),(1,0)],[(.22,.41),(.77,.41)]],
        "Y":[[(0,1),(.5,.53),(1,1)],[(.5,.53),(.5,0)]],
    }
    for letter, glyph in enumerate("BAY"):
        for stroke in strokes[glyph]:
            for a,b in zip(stroke,stroke[1:]):
                p=np.array([-.039-(letter*1.43+a[0])*.0034,.0178,.0080+a[1]*.0043])
                q=np.array([-.039-(letter*1.43+b[0])*.0034,.0178,.0080+b[1]*.0043])
                v=q-p
                w=np.array([-v[2],0,v[0]])/np.linalg.norm(v)*.00022
                polygon(6,[p-w,p+w,q+w,q-w],(0,1,0))
    for side in (-1,1):
        case([side*.059,0,.018],.008,.011,.012,.0025,2)

    def surface_sampler(faces, plane, height, fallback):
        tri = pos[faces]
        projected = tri[:,:,plane]
        lo,hi = projected.min(axis=1),projected.max(axis=1)
        def sample(x,y):
            point = np.array([x,y])
            ids = np.flatnonzero(np.all((lo<=point)&(hi>=point),axis=1))
            p = projected[ids]
            e,f,d = p[:,1]-p[:,0],p[:,2]-p[:,0],point-p[:,0]
            cross = lambda a,b: a[:,0]*b[:,1]-a[:,1]*b[:,0]
            den = cross(e,f)
            safe = np.where(abs(den)>1.e-12,den,1)
            u,v = cross(d,f)/safe,cross(e,d)/safe
            hits = (abs(den)>1.e-12)&(u>=0)&(v>=0)&(u+v<=1)
            h = tri[ids,:,height]
            result = h[:,0]+u*(h[:,1]-h[:,0])+v*(h[:,2]-h[:,0])
            return np.max(result[hits],initial=fallback)
        return sample

    coat_front = surface_sampler(body_faces,[0,2],1,-.025)
    shoulder = coat_faces[pos[coat_faces,2].max(axis=1)>1.31]
    coat_top = surface_sampler(shoulder,[0,1],2,1.30)

    for side in (-1,1):
        lug=world([side*.059,0,.021])
        samples=np.linspace(0,1,123)
        zs=lug[2]+samples*(1.362-lug[2])
        xs=(1-samples)*lug[0]+side*(samples*.095+.011*np.sin(np.pi*samples))
        edges=np.array([[coat_front(x+w,z) for w in (-.010,0,.010)] for x,z in zip(xs,zs)])
        tilt_y=gaussian_filter1d(np.clip((edges[:,2]-edges[:,0])/.020,-.32,.32),4)
        support=np.maximum(edges.max(axis=1)+.0025, (1-samples)*lug[1]+samples*.015)
        # Tension bridges small folds. One cross-section per station prevents the two
        # edges from independently snapping to opposing sides of shaggy lapels.
        depths=gaussian_filter1d(maximum_filter1d(support,11,mode="nearest"),4,mode="nearest")
        depths=np.maximum(depths,support)
        def strap_point(t,offset):
            return np.array([np.interp(t,samples,xs)+offset,
                             np.interp(t,samples,depths+tilt_y*offset),
                             np.interp(t,samples,zs)])
        left=np.array([strap_point(t,-.010) for t in samples])
        right=np.array([strap_point(t,.010) for t in samples])
        backing=np.array([0,-.0014,0])
        for i in range(len(samples)-1):
            front=np.array([left[i],right[i],right[i+1],left[i+1]])
            polygon(4,front,(0,1,0),False)
            polygon(4,front+backing,(0,-1,0),False)
            for edge,sign in ((left,-1),(right,1)):
                polygon(4,[edge[i],edge[i+1],edge[i+1]+backing,edge[i]+backing],(sign,0,0),False)
            for f in (.10,.90):
                a=left[i]*(1-f)+right[i]*f
                b=a*.32+.68*(left[i+1]*(1-f)+right[i+1]*f)
                a[1]+=.00045; b[1]+=.00045
                w=np.array([.00024,0,0])
                polygon(5,[a-w,a+w,b+w,b-w],(0,1,0),False)
        for t0,t1,u0,u1 in ((.40,.466,-.012,-.010),(.40,.466,.010,.012),
                              (.40,.406,-.012,.012),(.46,.466,-.012,.012),(.435,.441,-.012,.012)):
            p=[strap_point(t,u)+[0,.002,0] for t,u in ((t0,u0),(t0,u1),(t1,u1),(t1,u0))]
            polygon(2,p,(0,1,0),False)
        # Continue over the outside of the turned collar before disappearing
        # under the hair at the nape. Sample both edges on the actual shoulder.
        final=(left[-1]+right[-1])*.5
        t=np.linspace(0,1,55)
        a=t*np.pi/2
        crosswise=np.column_stack((np.cos(a),-side*np.sin(a),np.zeros_like(t)))
        centers=np.column_stack((final[0]*np.cos(a),final[1]*(1-t)-.106*np.sin(a),
                                 final[2]+.030*np.sin(np.pi*t)-.003*t))
        constraints=np.array([max(coat_top(*(p+w*d)[:2]) for w in (-.010,0,.010))+.0026
                              for p,d in zip(centers,crosswise)])
        heights=np.maximum(centers[:,2],constraints)
        centers[:,2]=np.maximum(heights,gaussian_filter1d(maximum_filter1d(heights,5),2))
        edges=np.stack((centers-.010*crosswise,centers+.010*crosswise),axis=1)
        edges[0]=[left[-1],right[-1]]
        for i in range(len(edges)-1):
            p,q=edges[i],edges[i+1]
            outward=np.cross(q.mean(0)-p.mean(0),crosswise[i])
            outward/=max(1.e-10,np.linalg.norm(outward))
            if outward[2]<0: outward=-outward
            face=np.array([p[0],p[1],q[1],q[0]])
            polygon(4,face,outward,False)
            polygon(4,face-.0014*outward,-outward,False)
            for fraction in (.10,.90):
                start=p[0]+fraction*(p[1]-p[0])+.00043*outward
                end=q[0]+fraction*(q[1]-q[0])+.00043*outward
                end=start+.67*(end-start)
                w=.00024*crosswise[i]
                polygon(5,[start-w,start+w,end+w,end-w],outward,False)

    primitives=[]
    for idx,group in enumerate(parts):
        tri=np.asarray(group,dtype=np.float32)
        n=np.cross(tri[:,1]-tri[:,0],tri[:,2]-tri[:,0])
        vertices=tri.reshape(-1,3)
        if idx==4:
            unique,inv=np.unique(vertices,axis=0,return_inverse=True)
            averages=np.zeros_like(unique)
            np.add.at(averages,inv.flatten(),np.repeat(n,3,axis=0))
            normals=averages[inv.flatten()]
        else:
            normals=np.repeat(n,3,axis=0)
        normals/=np.maximum(1e-12,np.linalg.norm(normals,axis=1,keepdims=True))
        # One UV unit per millimetre for the anti-aliased grip and webbing relief.
        textile_uv=vertices[:,[0,2]]*1000.
        primitives.append((vertices,normals,textile_uv,
                           np.arange(len(vertices)).reshape(-1,3)))
    return primitives,materials
