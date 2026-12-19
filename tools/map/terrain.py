"""Compile metric surface, coastline, street centre lines, bridge and transit paths."""
from geo import *
from PIL import Image,ImageDraw,ImageFilter
from scipy import ndimage as ndi

SIZE=(W,H)
GAP=10
ROADS={'motorway':16,'trunk':15,'primary':13,'secondary':12,'tertiary':9,
       'unclassified':7,'residential':6,'living_street':5,'service':4,'pedestrian':4,
       'cycleway':2,'footway':2,'path':2,'busway':7,'road':5}

def pixel(p): return int(p[0]+W/2),int(p[1]+H/2)
def polygon(draw,geo,val):
    for p in parts(geo):
        draw.polygon([pixel(v) for v in p.exterior.coords],val)
        for hole in p.interiors:draw.polygon([pixel(v) for v in hole.coords],0)

def contours(data):
    coasts=[LineString(c).intersection(WORLD) for i,t,c in data if t.get('natural')=='coastline']
    zones=list(ops.polygonize(ops.unary_union([WORLD.boundary,*coasts])))
    sea=next(g for g in zones if g.contains(Point(0,1250)))
    assert 1.e7<sea.area<1.35e7,'Check coastline connectivity before rebuilding'
    return WORLD.difference(sea),sea

def relief():
    raw=np.frombuffer(gzip.open(CACHE/'N35E129.hgt.gz','rb').read(),dtype='>i2').reshape(3601,3601)
    raw=raw[2560:3440,:990].astype('f4')
    raw[raw<0]=0
    raw=ndi.gaussian_filter(ndi.percentile_filter(raw,18,size=5),1.22)
    def sampling(xs,zs):
        lon,lat=unproject.transform(*np.meshgrid(xs,-zs))
        return ndi.map_coordinates(raw,[(36.-lat)*3600.-2560, (lon-129.)*3600.],order=1,mode='nearest')
    return sampling

def route_type(t):
    typ=t.get('highway','')
    return ROADS.get(typ,6 if typ.endswith('_link') else 0)

def elevated_road(i,t):
    return (t.get('name','')=='광안대로' and t.get('bridge') not in [None,'no'] and
            t.get('highway') in ('trunk','trunk_link'))

def save(file,arr):
    file.write_bytes(np.array(arr,dtype='<f4').tobytes())

def run():
    data=list(read_osm())
    land,sea=contours(data)
    mask=Image.new('L',SIZE)
    polygon(ImageDraw.Draw(mask),land,255)
    land_pixels=np.asarray(mask)[::5,::5]>0
    dist=ndi.distance_transform_edt(land_pixels)*5-ndi.distance_transform_edt(~land_pixels)*5
    coast=Image.fromarray(np.uint8(np.clip(190+dist*1.6,0,255))).resize(SIZE,Image.Resampling.BILINEAR)
    leaf,sand=[Image.new('L',SIZE) for _ in range(2)]
    ld,sd=ImageDraw.Draw(leaf),ImageDraw.Draw(sand)
    roads=[]
    beaches=[]
    cross=[]
    zebra=[]
    spans={}
    for i,t,c in data:
        if not LineString(c).intersects(WORLD):continue
        if t.get('natural')=='beach':
            poly=Polygon(c).buffer(0)
            beaches.append(poly)
            polygon(sd,poly,255)
            continue
        if t.get('natural') in ('wood','scrub','grassland') or t.get('leisure') in ('park','garden','golf_course','pitch') or t.get('landuse') in ('grass','forest','meadow','village_green','recreation_ground'):
            if len(c)>3: polygon(ld,Polygon(c).buffer(0),250 if t.get('natural')=='wood' else 174)
        width=route_type(t)
        if width==0 or t.get('tunnel','no')!='no' or num(t.get('layer'))<0:continue
        if t.get('footway')=='crossing' and t.get('bridge') is None:
            zebra.append(flat(c))
        if elevated_road(i,t) or i in [382760780,382760143]:
            if t.get('layer')=='2' or i in [382760780,382760143]:spans[i]=c
            continue
        lane=max(1,int(num(t.get('lanes'),round(width/3.3))))
        width=max(1.5,min(32.,num(t.get('width'),lane*3.27+.7 if 'lanes' in t else width)))
        for way in parts(LineString(c).intersection(WORLD),LineString):
            if way.length<2:continue
            if t.get('bridge','no')!='no' and not sea.intersection(way).is_empty and way.length>15 and width>=5:
                cross.append([round(width,2),flat(way.coords)])
            roads.append((width,way,i,lane,t.get('name',''),t.get('oneway') in ('yes','1'),t['highway']))
    # Sub-pixel curb distances. Preserve fractional coordinates before downsampling.
    road=Image.new('L',(W*3,H*3))
    draw=ImageDraw.Draw(road)
    for width,way,*_ in roads:
        for poly in parts(way.buffer(width*.5,quad_segs=4)):
            draw.polygon([(round((x+W/2)*3),round((z+H/2)*3)) for x,z in poly.exterior.coords],255)
    road=road.resize(SIZE,Image.Resampling.BILINEAR).filter(ImageFilter.GaussianBlur(.86))
    del draw
    # Order the continuous upper deck from its northern approach to Namcheon.
    ids=[382760143,382760780,77488336,382760147,382760142,382760156,580959059,580959067,382760546]
    line=[]
    for id_ in ids:
        pts=spans[id_]
        if line:
            assert math.dist(line[-1],pts[0])<1.0
        line.extend(pts[int(bool(line)):])
    bridge=LineString(line)
    midpoint=bridge.project(Point(-513,803))
    points=np.array([bridge.interpolate(pos).coords[0] for pos in np.arange(midpoint//25*-25,bridge.length-midpoint,25)+midpoint])
    start=int(midpoint//25)
    heights=np.interp(np.arange(len(points))-start,[-start,-34,-18,-10,0,10,18,37,len(points)-start-1],[0,24,40,44,45,44,40,21,0])
    deck=np.column_stack([points[:,0],heights,points[:,1]]).round(3)
    image=Image.merge('RGBA',(road,leaf,sand,coast))
    image.save(OUT/'surface.bin',format='PNG',compress_level=3)
    # More conservative ground levels on built-up plains, without removing the ridgelines.
    sample=relief()
    def ground(spanx,spanz,gap):
        xs=np.arange(-spanx,spanx+1,gap,dtype=float)
        zs=np.arange(-spanz,spanz+1,gap,dtype=float)
        grid=sample(xs,zs)
        return np.maximum(0.,grid-7.)*np.clip((grid-8.)/24.,0,1)
    outer=ground(6600,5400,60)
    save(OUT/'hills.bin',outer)
    grid=ground(W//2,H//2,GAP)
    d=ndi.map_coordinates(dist,np.array(np.meshgrid(np.arange(grid.shape[0])*2.,np.arange(grid.shape[1])*2.,indexing='ij')),order=1,mode='nearest')
    grid*=np.clip((d-20.)/185.,0,1)
    foreshore=np.array(sand.resize((grid.shape[1],grid.shape[0]),Image.Resampling.BILINEAR))/255.
    grid+=np.where(d<0,np.maximum(-5.,d*.27),0.)*np.where(foreshore>.1,.79,1.)
    grid=ndi.gaussian_filter(grid,.49)
    save(OUT/'elevation.bin',grid)
    (CACHE/'land.wkb').write_bytes(land.wkb)
    (CACHE/'beach.wkb').write_bytes(sh.union_all(beaches).wkb)
    info={'roads':[[i,round(w,2),lane,int(one),name,flat(g.coords)] for w,g,i,lane,name,one,ty in roads if w>=3.5],
          'crossings':cross,'zebra':zebra,'bridge':deck.tolist(),'center':start,'km':round(sum(g.length for w,g,*_ in roads)/1000,2),
          'way_count':len(set(r[2] for r in roads)),'origin':[LON,LAT]}
    write_json(OUT/'streets.json',info)
    print('Bridge at',deck[start],'first/last',deck[0],deck[-1],start,len(deck),'height',grid.min(),grid.max())
    print(len(roads),'roads, total',info['km'],'km. Motor roads',len(info['roads']),'Crossings',len(cross))

if __name__=='__main__':run()
