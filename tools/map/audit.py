"""Compare the actual packed game records with AL_D010's SHP + DBF, not the pre-export CSV."""
import io,struct,zlib,sys
from zipfile import ZipFile
import shapefile
from geo import *

def read_binary():
    f=(OUT/'footprints.bin').read_bytes()
    data=zlib.decompress(f[4:])
    assert len(data)==int.from_bytes(f[:4],'little')
    i=0
    while i<len(data):
        x,z,ground,h,skin,n,levels,key,source=struct.unpack_from('<5f4I',data,i)
        i+=36
        poly=Polygon(np.frombuffer(data,dtype='<f4',count=n*2,offset=i).reshape(n,2))
        i+=n*8
        yield key,source,levels,h,x,z,poly

def check(path):
    z=ZipFile(path)
    nms={s[-3:]:s for s in z.namelist()}
    rd=shapefile.Reader(shp=io.BytesIO(z.read(nms['shp'])),shx=io.BytesIO(z.read(nms['shx'])))
    dbf=z.open(nms['dbf'])
    n,size,step=struct.unpack_from('<IHH',dbf.read(32),4)
    header=dbf.read(size-32)
    fields={};index=1
    for j in range(0,len(header)-1,32):
        nm=header[j:j+11].strip(b'\0').decode()
        width=header[j+16]
        fields[nm]=slice(index,index+width)
        index+=width
    records=list(read_binary())
    required={rec[0] for rec in records}
    from collections import defaultdict
    raw=defaultdict(list)
    def value(row,col):return num(row[fields[col]].strip(b' \0').decode('ascii','replace'))
    for first in range(0,n,4096):
        chunk=dbf.read(4096*step)
        for k in range(len(chunk)//step):
            row=chunk[k*step:(k+1)*step]
            uid=int(row[fields['A0']].strip())
            if uid in required:
                raw[uid].append((first+k,value(row,'A16'),value(row,'A26')))
    assert required==set(raw)
    tr=Transformer.from_crs('EPSG:5186','EPSG:4326',always_xy=True)
    locate=Transformer.from_crs(CRS_LOCAL,5186,always_xy=True)
    gaps=[];delta=[];floors=0
    for uid,src,f,h,x,z,poly in records:
        # A0 can repeat between districts. Resolve by the projected source bbox,
        # then use the nearest original vertices, not a city-wide dictionary key.
        tx,ty=locate.transform(x,-z)
        matches=[]
        for j,reg,fl in raw[uid]:
            candidate=rd.shape(j)
            x0,y0,x1,y1=candidate.bbox
            if not (x0-1<=tx<=x1+1 and y0-1<=ty<=y1+1):continue
            lon,lat=tr.transform(*zip(*candidate.points))
            points=xz(list(zip(lon,lat)))
            ds=sh.points(np.array(poly.exterior.coords))
            matches.append((float(np.max(sh.distance(ds,sh.multipoints(points)))),reg,fl))
        assert matches,(uid,x,z)
        gap,reg,fl=min(matches)
        # Corners of the simplified exported polygon should be source vertices.
        gaps.append(gap)
        if src%16==0:delta.append(abs(h-reg))
        if src<16:
            assert f==fl,(uid,f,fl)
            floors+=1
    summary={'records':len(records),'corner_median_m':round(float(np.median(gaps)),5),
             'corner_max_m':round(float(max(gaps)),5),'over_2cm':sum(int(x>.02) for x in gaps),
             'A16_checked':len(delta),'A16_max_difference_m':round(float(max(delta)),6),
             'A26_checked':floors}
    print(summary)
    assert max(delta)<.0051
    assert max(gaps)<.03
    write_json(CACHE/'audit.json',summary)

if __name__=='__main__':check(sys.argv[1])
