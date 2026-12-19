"""Optional CC BY 4.0 height estimates. Never substitute these outlines for AL_D010."""
from geo import *
import shapefile
path=CACHE/'model/South_Korea'
r=shapefile.Reader(str(path)+'.shp')
points=np.memmap(str(path)+'.shp',mode='r',dtype='u1')
offsets=np.memmap(str(path)+'.shx',mode='r',offset=100,dtype='>u4')[::2].astype('i8')*2
with (CACHE/'estimates.jsonl').open('w') as f:
    for a in range(0,len(offsets),80000):
        b=points[offsets[a:a+80000,None]+np.arange(12,44)].copy().view('<f8')
        use=(b[:,0]<129.178)&(b[:,2]>129.09)&(b[:,1]<35.184)&(b[:,3]>35.12)
        for j in np.flatnonzero(use).tolist():
            obj=r.shape(a+j)
            if obj is None or not obj.points:continue
            pts=xz(obj.points)
            h=r.record(a+j)[1]
            if h and 2<=h<150:
                f.write(json.dumps([round(h,2),flat(pts)])+'\n')
