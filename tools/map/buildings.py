"""Compile city blocks, preserving geographic metres and recording each height source."""
from geo import *
import mapbox_earcut as earcut
import zlib,io
from collections import defaultdict
from PIL import Image,ImageDraw
from scipy import ndimage as ndi

def match_set(source):
    polys=[];attributes=[]
    for p,attr in source:
        if p.is_valid and p.area>=6:
            polys.append(p);attributes.append(attr)
    return sh.STRtree(polys),polys,attributes

def best(group,p):
    tree,polys,attr=group
    found=None
    score=.36
    for k in tree.query(p):
        q=polys[k]
        overlap=p.intersection(q).area
        iou=overlap/(p.area+q.area-overlap)
        if iou>score:
            found=attr[k]
            score=iou
    return found

def osm_buildings():
    for i,t,c in read_osm():
        if 'building' not in t or len(c)<4: continue
        h,l=num(t.get('height')),int(num(t.get('building:levels')))
        if 2.5<=h<=420 or 1<=l<=105:yield Polygon(c),(h,l)

def estimated():
    source=CACHE/'estimates.jsonl'
    if source.exists():
        for line in source.open():
            h,xy=json.loads(line)
            yield Polygon(np.reshape(xy,(-1,2))),h

def usable(h,levels):
    return 2.4<=h<=425 and (not levels or 1.95<=h/levels<=9.)

def group_keys(t,fl):
    band=sum(fl>k for k in [1,2,4,8,15,30])
    return [(t,fl,1),(t,band,2),('*',fl,3),('*',band,4)]

def rates(records,validate=False):
    groups=defaultdict(list)
    for uid,t,_,_,_,h,fl,_,_ in records:
        if (validate and int(uid)%5==0) or not fl or not usable(h,fl):continue
        for key in group_keys(t.strip('\0'),fl):groups[key].append(h/fl)
    return {k:float(np.median(v)) for k,v in groups.items() if len(v)>=8}

def from_levels(t,f,model):
    return next((model[k] for k in group_keys(t,f) if k in model),3.12 if t in ('01000','02000') else 3.72)*f

def get_height(p,t,h,levels,total,osm,global_est,model):
    unit=3.04 if t in ('01000','02000') else 3.73
    if not 0<levels<110:levels=0
    if usable(h,levels):
        return h,'register',levels or max(1,round(h/unit))
    if levels:return from_levels(t,levels,model),'floors',levels
    other=best(osm,p)
    if other:
        oh,ol=other
        if 2.4<=oh<=425:return oh,'osm_m',ol or max(1,round(oh/unit))
        if 1<=ol<=105:return ol*unit+.72,'osm_floors',ol
    h2=best(global_est,p)
    if h2:return h2,'model',max(1,round(h2/unit))
    if total>10 and .35<total/p.area<60:
        f=max(1,round(total/p.area))
        return unit*f,'floor_area',f
    return 0.,'neighbour',0

def dskey(x,z):return int(x//130),int(z//130)
def data():
    osm,est=match_set(osm_buildings()),match_set(estimated())
    known=defaultdict(list)
    seen=set()
    records=[]
    raw=[json.loads(row) for row in (CACHE/'register.jsonl').open(encoding='utf8')]
    model=rates(raw)
    test_model=rates(raw,True)
    validation=[]
    for uid,t,usage,name,dong,h,fl,total,c in raw:
        p=Polygon(np.reshape(c,(-1,2)))
        if not p.is_valid:p=p.buffer(0)
        if not isinstance(p,Polygon) or p.area<3:continue
        x,z=p.centroid.coords[0]
        stamp=round(x,1),round(z,1),int(p.area)
        if stamp in seen:continue
        seen.add(stamp)
        playable=WORLD.contains(p.centroid)
        t=t.strip('\0')
        height,method,floors=get_height(p,t,h,fl,total,osm,est,model)
        if playable and fl and method=='register' and int(uid)%5==0:
            validation.append(abs(h-from_levels(t,fl,test_model)))
        if not playable and p.area<120 and height<10:continue
        if height>0:known[dskey(x,z)].append(height)
        label=(name.strip('\0')+' '+dong.strip('\0')).strip() if h>55 or p.area>800 else ''
        records.append([p,x,z,height,method,floors,playable,uid,t,label,fl])
    print('Held-out registered buildings',len(validation),'median/mean abs difference m',np.median(validation),np.mean(validation))
    for r in records:
        if not r[3]:
            vals=known[dskey(r[1],r[2])]
            r[3]=round(min(16.,max(3.,np.median(vals) if vals else 7.)),1)
            if r[0].area<38:r[3]=min(r[3],4.1)
            r[5]=max(1,round(r[3]/3.3))
    return records

class Mesh:
    def __init__(self):self.v=[];self.i=[]
    def add(self,xy,bot,top,levels,uid,kind,roof=True):
        v=self.v;i=self.i
        n=len(xy)
        for k,(x,z) in enumerate(xy):
            u,w=xy[(k+1)%n]
            m=math.hypot(u-x,w-z)
            if m<.04:continue
            nx,nz=(w-z)/m,(x-u)/m
            repeat=max(1,round(m/(2.78 if kind<1 else 1.87)))
            if kind<2 and m<1.24:repeat=m*.5
            j=len(v)
            v.extend([(x,bot,z,nx,0,nz,0,0,uid,kind),(u,bot,w,nx,0,nz,repeat,0,uid,kind),
                      (u,top,w,nx,0,nz,repeat,levels,uid,kind),(x,top,z,nx,0,nz,0,levels,uid,kind)])
            i.extend([j,j+1,j+2,j,j+2,j+3])
        if roof:
            idx=earcut.triangulate_float64(np.array(xy,dtype='f8'),np.array([n],dtype='u4'))
            i.extend((idx+len(v)).tolist())
            v.extend((x,top,z,0,1,0,0,0,uid,kind) for x,z in xy)
    def write(self,f):
        v=np.array(self.v,dtype='<f4')
        f.write(struct.pack('<2I',len(v),len(self.i)))
        for k,l in [(0,3),(3,6),(6,8),(8,10)]:f.write(v[:,k:l].tobytes())
        f.write(np.array(self.i,dtype='<i4').tobytes())

def height_at(g,x,z):
    return float(g[int(np.clip(round((z+2150)/10),0,430)),int(np.clip(round((x+2800)/10),0,560))])

def savepacked(out,file):
    buf=file.getvalue()
    out.write_bytes(struct.pack('<I',len(buf))+zlib.compress(buf,4))
    print(out.name,len(buf),'->',out.stat().st_size)

def run():
    records=data()
    print('footprints',len(records),flush=True)
    grid=np.fromfile(OUT/'elevation.bin',dtype='<f4').reshape(431,561)
    hills=np.fromfile(OUT/'hills.bin',dtype='<f4').reshape(181,221)
    raw=Image.open(OUT/'surface.bin').convert('RGBA')
    thumb=np.array(raw.resize((2240,1720)))
    map_rgb=np.full((1720,2240,3),(36,53,69),dtype='uint8')
    map_rgb[thumb[:,:,1]>80]=(43,84,77)
    map_rgb[thumb[:,:,2]>60]=(180,151,100)
    map_rgb[thumb[:,:,0]>85]=(93,117,134)
    map_rgb[thumb[:,:,3]<190]=(12,68,102)
    img=Image.fromarray(map_rgb)
    mapdraw=ImageDraw.Draw(img)
    def pixel(p):return round((p[0]+2800)*.4),round((p[1]+2150)*.4)
    blocks=defaultdict(list)
    for v in records:blocks[int(v[1]//260),int(v[2]//260)].append(v)
    game=io.BytesIO();meta=[];counts=Counter();annotated=[]
    packed=io.BytesIO()
    packed.write(struct.pack('<I',len(blocks)))
    nvert=0
    for chunk in blocks.values():
        mesh=Mesh()
        for p,x,z,h,src,f,active,osm_id,t,label,original_floors in chunk:
            h=round(h,2)
            key=len(meta)+1 if active else 0
            seed=(int(osm_id)*.37287267)%1*.985
            kind=1 if h>118 or t in ('14000','15000','07000') else (0 if t in ('02000','01000') else 2)
            if t in ('17000','18000') or p.area<28:kind=3
            q=p.simplify(.14 if active else .8)
            if not q.exterior.is_ccw:q=sh.reverse(q)
            xy=list(q.exterior.coords)[:-1]
            y=height_at(grid,x,z)
            if not active:y=float(hills[round((z+5400)/60),round((x+6600)/60)])
            # The measured reference point is the local street level.
            ext=min(y,min(height_at(grid,*a) for a in xy))-.32
            top=y+h
            if active:
                counts[src]+=1
                meta.append([osm_id,src,h,f,round(x,2),round(z,2),label])
                source=['register','floors','osm_m','osm_floors','model','floor_area','neighbour'].index(src)
                game.write(struct.pack('<5f4I',x,z,y,h,kind+seed,len(xy),f,int(osm_id),source+(0 if original_floors else 16)))
                game.write(np.array(xy,dtype='<f4').tobytes())
                mapdraw.polygon([pixel(a) for a in xy],(151,179,194) if h>=48 else (83,103,121))
            if h>9 and p.area>102 and active:
                center=q.representative_point()
                half=min(5.,center.distance(q.boundary)*.66)
                if half>1.1:
                    roof=top-min(2.35,h*.065)
                    x0,z0=center.coords[0]
                    cap=[(x0-half,z0-half*.71),(x0+half,z0-half*.71),(x0+half,z0+half*.71),(x0-half,z0+half*.71)]
                    mesh.add(cap,roof-.12,top,1,key,3.+seed)
                    top=roof
            mesh.add(xy,ext,top,f,key,kind+seed)
        mesh.write(packed)
        nvert+=len(mesh.v)
    # Map and traffic use the same bridge coordinates.
    streets=json.loads((OUT/'streets.json').read_text(encoding='utf8'))
    for _,route in streets['crossings']:
        mapdraw.line([pixel(x) for x in np.reshape(route,(-1,2))],(157,183,193),3)
    mapdraw.line([pixel((x,z)) for x,_,z in streets['bridge']],(222,225,215),8)
    img.save(OUT/'atlas.png')
    print('active',len(meta),'vertices',nvert,dict(counts))
    savepacked(OUT/'footprints.bin',game)
    savepacked(OUT/'blocks.bin',packed)
    write_json(OUT/'stats.json',dict(total=len(meta),heights=counts,vertices=nvert))
    write_json(OUT/'landmarks.json',{str(i):v[6] for i,v in enumerate(meta,1) if v[2]>=55 and v[6] and '?' not in v[6]})
    write_json(CACHE/'index.json',meta)
if __name__=='__main__':run()
