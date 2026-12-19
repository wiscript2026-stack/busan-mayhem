"""Suyeong Bay local engineering grid. Unit = 1 metre. x east, z south."""
import gzip, json, math, re, os, struct
from collections import Counter
from pathlib import Path
import numpy as np
from pyproj import CRS,Transformer
from shapely.geometry import box, Polygon, LineString, Point, MultiPolygon, shape
import shapely as sh
from shapely import ops
ROOT=Path(__file__).resolve().parents[2]
CACHE=ROOT/'.qa'
OUT=ROOT/'native/map'
OUT.mkdir(exist_ok=True)
LON,LAT=129.134,35.153
W,H=5600,4300
WORLD=box(-W/2,-H/2,W/2,H/2)
CRS_LOCAL=CRS(f'+proj=aeqd +lat_0={LAT} +lon_0={LON} +datum=WGS84 +units=m')
project=Transformer.from_crs(4326,CRS_LOCAL,always_xy=True)
unproject=Transformer.from_crs(CRS_LOCAL,4326,always_xy=True)

def xz(coords,trans=project):
    x,y=trans.transform(*zip(*coords))
    return np.stack((x,np.negative(y)),axis=-1)

def parts(obj,kind=Polygon):
    if isinstance(obj,kind):
        if not obj.is_empty: yield obj
    elif hasattr(obj,'geoms'):
        for p in obj.geoms: yield from parts(p,kind)

def read_osm():
    with open(CACHE/'busan-osm.jsonl',encoding='utf8') as f:
        for line in f:
            i,t,p=json.loads(line)
            yield i,t,xz(p)

def num(v,d=0.):
    n=re.search(r'-?[0-9]+(?:\.[0-9]+)?',str(v))
    return float(n.group()) if n else d

def flat(coords):
    return np.round(np.asarray(coords),2).reshape(-1).tolist()

def write_json(file,data):
    file.write_text(json.dumps(data,ensure_ascii=False,allow_nan=False,separators=(',',':')),encoding='utf8')

if __name__=='__main__':
    stats=Counter()
    for i,t,c in read_osm():
        x,y=c.mean(axis=0)
        if not WORLD.contains(Point(x,y)) and t.get('natural')!='coastline':continue
        if 'building' in t:
            stats['buildings']+=1
            stats['height']+=int('height' in t)
            stats['levels']+=int('building:levels' in t)
        if 'highway' in t:stats[t['highway']]+=1
        if ('광안' in t.get('name','') and t.get('bridge')) or t.get('natural')=='beach' or ('building' in t and num(t.get('building:levels'))>=65):
            print(i,t.get('name'),t.get('highway'),t.get('layer'),t.get('height'),t.get('building:levels'),len(c),np.round(c[0]),np.round(c[-1]))
    print(stats)
