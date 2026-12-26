"""Fit the photographer's knit under-sleeve to the scanned wrist in metres."""
import numpy as np
from scipy.ndimage import gaussian_filter1d


def wrist_center(z):
    return np.column_stack((.244-.28*(z-1.333), .099+.13*(z-1.333)))


def wrist_top(angle):
    # The palm side of the sleeve drops away from the raised heel of the hand.
    return 1.3355-.0130*np.sin(angle)-.0015*np.cos(angle)+.0013*np.sin(2*angle+1.15)


class Undersleeve:
    def __init__(self, pos, faces, skin):
        tri = pos[faces[skin]].astype(float)
        tri = tri[(tri[:,:,0].mean(1)>.18)&(tri[:,:,2].min(1)<1.369)]
        e,f = tri[:,1]-tri[:,0],tri[:,2]-tri[:,0]
        n = np.cross(e,f)
        squared = np.maximum((n*n).sum(1),1.e-20)
        self.angle = np.linspace(-np.pi,np.pi,192,endpoint=False)
        self.direction = np.stack((np.cos(self.angle),np.sin(self.angle)),axis=1)
        top = wrist_top(self.angle)

        def section(z):
            center = wrist_center(z)
            radii = np.full(len(z),np.nan)
            for i,xy in enumerate(center):
                ray = self.direction[i]
                origin = np.array([*xy,z[i]])
                denom = n[:,:2]@ray
                distance = np.einsum("ij,ij->i",n,tri[:,0]-origin)/np.where(abs(denom)>1.e-13,denom,1)
                delta = origin+distance[:,None]*np.r_[ray,0.]-tri[:,0]
                b = np.einsum("ij,ij->i",np.cross(delta,f),n)/squared
                c = np.einsum("ij,ij->i",np.cross(e,delta),n)/squared
                hits = (b>=0)&(c>=0)&(b+c<=1)&(distance>.012)&(distance<.049)
                if np.any(hits):
                    radii[i] = np.min(distance[hits])
            valid = np.isfinite(radii)
            if valid.sum()<len(z)*.70:
                raise ValueError("Missing wrist surface under the knit edge")
            filled = np.interp(self.angle,self.angle[valid],radii[valid],period=2*np.pi)
            return gaussian_filter1d(filled,1.45,mode="wrap")

        self.radius = section(top)
        self.taper = np.clip((section(top+.005)-self.radius)/.005,-.22,.22)

    def tuck_old_cuff(self, pos):
        z = pos[:,2]
        center = wrist_center(z)
        delta = pos[:,:2]-center
        r = np.linalg.norm(delta,axis=1)
        a = np.arctan2(delta[:,1],delta[:,0])
        below = wrist_top(a)-z
        rest = np.interp(a,self.angle,self.radius,period=2*np.pi)
        taper = np.interp(a,self.angle,self.taper,period=2*np.pi)
        rest -= taper*below
        # Pull only the inner scanned lip beneath the new fabric; the outer
        # turned-back melton sleeve surrounds the knit as a separate layer.
        hide = ((below>.0005)&(below<.046)&(r>rest-.0016)&(r<rest+.026))
        blend = np.clip((below-.0005)/.003,0,1)*np.clip((.042-below)/.005,0,1)
        edge=np.clip((r-rest-.007)/.019,0,1)
        blend*=1-edge*edge*(3-2*edge)
        fit = pos.copy()
        target = r[hide]-np.clip(r[hide]-rest[hide]+.0016,0,.010)
        fit[hide,:2] += delta[hide]*((target/r[hide]-1)*blend[hide])[:,None]
        return fit

    def old_opening(self, points):
        """Scan facets below the knit belong to the tucked fabric, including skin-coloured scan bleed."""
        z=points[:,2]
        delta=points[:,:2]-wrist_center(z)
        a=np.arctan2(delta[:,1],delta[:,0])
        below=wrist_top(a)-z
        return (below>.003)&(below<.061)&(np.linalg.norm(delta,axis=1)<.087)&(z>1.257)

    def mesh(self):
        a = self.angle
        # Outer wall, softly turned top and a short inside return. The last
        # ring seats inside the skin so the contact closes from every angle.
        rings = ((-.045,.0060),(-.034,.0049),(-.023,.0043),(-.015,.0034),
                 (-.008,.0028),(-.004,.0024),(-.002,.00225),(-.0009,.00195),
                 (0,.00135),(.00030,.00065),(0,-.00015),(-.0008,-.00115),(-.0035,-.0017))
        points,uv = [],[]
        phase = .00025*np.sin(6*a+.3)+.00016*np.sin(11*a-.9)
        for h,ease in rings:
            z = wrist_top(a)+h+phase
            drape = (.00060*np.sin(5*a+h*33)+.00033*np.sin(8*a-h*51))*np.clip(-h/.025,0,1)
            r = self.radius+h*self.taper+ease+drape
            ring = np.column_stack((wrist_center(z)+r[:,None]*self.direction,z))
            points.append(np.vstack((ring,ring[:1])))
            uv.append(np.column_stack((np.linspace(0,72,len(a)+1),np.full(len(a)+1,h/.00245))))
        p = np.stack(points)
        across = np.roll(p[:,:-1],-1,axis=1)-np.roll(p[:,:-1],1,axis=1)
        along = np.gradient(p[:,:-1],axis=0)
        n = np.cross(across,along)
        n /= np.maximum(1.e-12,np.linalg.norm(n,axis=2,keepdims=True))
        n = np.concatenate((n,n[:,:1]),axis=1)
        j,i = np.mgrid[:len(rings)-1,:len(a)]
        start = j*(len(a)+1)+i
        up = start+len(a)+1
        indices = np.stack((np.stack((start,start+1,up+1),axis=-1),
                            np.stack((start,up+1,up),axis=-1)),axis=2)
        return p.reshape(-1,3),n.reshape(-1,3),np.vstack(uv),indices.reshape(-1,3)
