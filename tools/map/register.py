"""Read only required attributes and cropped footprints from the official AL_D010 SHP archive."""
import struct,sys,io
from zipfile import ZipFile
import shapefile
from geo import *

CROP=WORLD.buffer(850,join_style=2)
def read(zipfile):
    z=ZipFile(zipfile)
    files={n[-3:].lower():n for n in z.namelist() if 'AL_D010_26' in n.upper()}
    src=CRS(z.read(files['prj']).decode())
    local=Transformer.from_crs(src,CRS_LOCAL,always_xy=True)
    inverse=Transformer.from_crs(CRS_LOCAL,src,always_xy=True)
    cx,cy=inverse.transform(0.,0.)
    shp=z.read(files['shp'])
    idx=z.read(files['shx'])
    # Use the SHX record offsets to prefilter by projected bbox before reading any attributes.
    offsets=np.frombuffer(idx,dtype='>u4',offset=100)[::2].astype('i8')*2
    bbox=np.frombuffer(shp,dtype='V1')[offsets[:,None]+np.arange(12,44)].copy().view('<f8')
    keep=(bbox[:,0]<cx+3850)&(bbox[:,2]>cx-3850)&(bbox[:,1]<cy+3200)&(bbox[:,3]>cy-3200)
    reader=shapefile.Reader(shp=io.BytesIO(shp),shx=io.BytesIO(idx))
    data=z.open(files['dbf'])
    n,size,step=struct.unpack_from('<IHH',data.read(32),4)
    assert n==len(offsets)
    fields=data.read(size-32)
    cols={}
    at=1
    for k in range(0,len(fields)-1,32):
        nm=fields[k:k+11].strip(b'\0').decode('ascii')
        width=fields[k+16]
        cols[nm]=slice(at,at+width)
        at+=width
    assert at==step and {'A0','A8','A16','A26'}<=cols.keys()
    stats=Counter()
    with (CACHE/'register.jsonl').open('w',encoding='utf8') as f:
        for start in range(0,n,2048):
            records=data.read(step*2048)
            for j in np.flatnonzero(keep[start:start+2048]).tolist():
                buf=records[j*step:(j+1)*step]
                if buf[0:1]==b'*':continue
                def value(field):return buf[cols['A'+str(field)]].strip(b' \x00').decode('cp949','replace')
                obj=reader.shape(start+j)
                if obj is None or not obj.points:continue
                pts=xz(obj.points,local)
                cuts=[*obj.parts,len(pts)]
                rings=[pts[a:b] for a,b in zip(cuts,cuts[1:]) if b-a>=4]
                for ring in rings:
                    poly=Polygon(ring)
                    # ESRI outer rings are clockwise; the local south axis reverses them.
                    if not poly.exterior.is_ccw and len(rings)>1:continue
                    if not poly.is_valid:poly=poly.buffer(0)
                    for p in parts(poly):
                        if p.area<3. or not CROP.contains(p.centroid):continue
                        h,l=round(num(value(16)),2),int(num(value(26)))
                        item=[value(0),value(8),value(9),value(24),value(25),h,l,round(num(value(14)),1),flat(p.exterior.coords)]
                        f.write(json.dumps(item,ensure_ascii=False,separators=(',',':'))+'\n')
                        if WORLD.contains(p.centroid):
                            stats['buildings']+=1
                            stats['A16']+=int(2<h<400)
                            stats['A26']+=int(l>0)
                            stats['neither']+=int(h<2 and l<1)
                            if h>215 or l>=64:print(item[:7],np.round(p.centroid.coords[0]),int(p.area))
    print(files['shp'],src.to_epsg(),n,stats)
if __name__=='__main__':
    read(sys.argv[1] if len(sys.argv)>1 else sorted((ROOT/'map-input').glob('AL_D010_26*.zip'))[-1])
