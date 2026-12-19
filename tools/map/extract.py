"""Extract roads, buildings and land cover for Suyeong Bay from a Geofabrik OSM PBF."""
from pathlib import Path
import json,sys,os
import osmium as osm
from collections import Counter

ROOT=Path(__file__).resolve().parents[2]
CACHE=ROOT/'.qa'
OUT=CACHE/'busan-osm.jsonl'
BOUNDS=129.072,35.096,129.209,35.215
KEYS='building building:part highway natural water landuse leisure man_made bridge railway aeroway'.split()

def main(pbf):
    x1,y1,x2,y2=BOUNDS
    fp=osm.FileProcessor(os.path.relpath(pbf)).with_locations('flex_mem').with_filter(osm.filter.EntityFilter(osm.osm.WAY)).with_filter(osm.filter.KeyFilter(*KEYS))
    stats=Counter()
    print(fp.header.get('osmosis_replication_timestamp'),flush=True)
    with OUT.open('w',encoding='utf-8') as out:
        for w in fp:
            nodes=w.nodes
            if not len(nodes) or not nodes[0].location.valid(): continue
            loc=nodes[0].location
            if not (x1<loc.lon<x2 and y1<loc.lat<y2):
                if w.tags.get('natural')!='coastline': continue
                if not any(x1<n.lon<x2 and y1<n.lat<y2 for n in nodes if n.location.valid()): continue
            tags=dict(w.tags)
            points=[(n.lon,n.lat) for n in nodes if n.location.valid()]
            if len(points)<2: continue
            out.write(json.dumps([w.id,tags,points],ensure_ascii=False,separators=(',',':'))+'\n')
            if 'building' in tags:
                stats['buildings']+=1
                stats['levels']+=int('building:levels' in tags)
                stats['height']+=int('height' in tags)
            stats['coast']+=int(tags.get('natural')=='coastline')
            stats['roads']+=int('highway' in tags)
    print(stats)

if __name__=='__main__':
    main(Path(sys.argv[1]) if len(sys.argv)>1 else CACHE/'korea.osm.pbf')
