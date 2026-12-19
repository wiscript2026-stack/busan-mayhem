"""Bake directed, multi-source shortest paths on the full Suyeong Bay extract."""
from collections import defaultdict
from heapq import heapify, heappush, heappop
from geo import *
from terrain import elevated_road, route_type

# Station centroids (local metres). The two fictional support staging points
# represent broad districts, not facility locations, gates or access routes.
ORIGINS = [
    ('수영경찰서', -1950, -2241),  # 수미로14번길 13
    ('남부경찰서', -4044, -7),     # OSM 498993932
    ('해운대경찰서', -1129, -3647), # OSM 623236752
    ('연제경찰서', -2677, -3315),  # OSM 780752425
    ('남구 지원대', -2600, 3850),
    ('해운대 지원대', 4100, -2600),
]


def direction(i, t):
    if t.get('highway') in ('pedestrian','footway','cycleway','path','busway') or not route_type(t):
        return None
    if t.get('area') == 'yes':
        return None
    if elevated_road(i,t) or i in (382760780,382760143):
        return None  # Destructible bridge has separate approaches from each shore.
    if t.get('service') in ('parking_aisle','driveway','emergency_access','drive-through'):
        return None
    access = next((t[k] for k in ('motorcar','motor_vehicle','vehicle','access') if k in t), '')
    if access in ('no','private','customers','permit','delivery','agricultural','destination'):
        return None
    default = 'yes' if t.get('junction') == 'roundabout' or t['highway'] == 'motorway' else 'no'
    flow = t.get('oneway',default)
    return -1 if flow in ('-1','reverse') else int(flow in ('1','yes','true'))


def shortest(graph, starts):
    result = {}
    queue = [(0., source, node, None) for source,node in starts]
    heapify(queue)
    while queue:
        distance, source, node, prev = heappop(queue)
        if node in result:
            continue
        result[node] = (round(distance,2), source, prev)
        for other, cost in graph[node].items():
            if other not in result:
                heappush(queue, (distance+cost, source, other, node))
    return result


def verify_routes(graph, origins, data):
    """Independently verify the exported directed trees and winner at every stop."""
    from scipy.sparse import csr_matrix
    from scipy.sparse.csgraph import dijkstra
    vertices = set(graph).union(q for adj in graph.values() for q in adj)
    index = {p:i for i,p in enumerate(vertices)}
    edges = [(index[a],index[b],w) for a,adj in graph.items() for b,w in adj.items()]
    src,dst,cost = zip(*edges)
    network = csr_matrix((cost,(src,dst)),shape=(len(index),len(index)))
    distances = dijkstra(network, directed=True, indices=[index[p] for _,p in origins])
    points = data['points']
    for rows,group in zip(data['routes'],(slice(0,4),slice(4,6))):
        for p,row in zip(points,rows):
            if not row:
                continue
            length,station,prev = row[:3]
            assert abs(length-distances[group,index[p]].min()) < .006, 'Nonminimal route'
            assert abs(length-distances[station,index[p]]) < .006, 'Incorrect origin'
            if prev < 0:
                assert length == 0. and p == origins[station][1]
            else:
                assert rows[prev][1] == station
                assert abs(rows[prev][0]+graph[points[prev]][p]-length) < .011
        for _,anchors in data['links'].values():
            assert all(rows[k] for _,k in anchors)
    print('Verified directed paths against six independent shortest-path tables.')


def build():
    streets = json.loads((OUT/'streets.json').read_text('utf8'))
    graph = defaultdict(dict)
    covered = set()
    access = set()
    way_flow = {}
    # Join only shared OSM vertices. A geometric crossing is not a turn.
    for i,t,c in read_osm():
        flow = direction(i,t)
        if flow is None:
            continue
        way_flow[i] = flow
        underground = t.get('tunnel','no') != 'no' or num(t.get('layer')) < 0
        coords = list(map(tuple,c.round(2).tolist()))
        for a,b in zip(coords,coords[1:]):
            if a == b:
                continue
            endpoints = [a,b]
            if WORLD.boundary.intersects(LineString(endpoints)):
                cut = LineString(endpoints).intersection(WORLD)
                if isinstance(cut,LineString) and not cut.is_empty:
                    endpoints[1:1] = list(map(tuple,np.round(cut.coords,2).tolist()))
            for start,end in zip(endpoints,endpoints[1:]):
                if start == end:
                    continue
                # Intermediate points let us snap to long blocks near a station.
                count = math.ceil(math.dist(start,end)/32)
                p = start
                for j in range(1,count+1):
                    q = end if j == count else tuple(round(x+(y-x)*j/count,2) for x,y in zip(start,end))
                    length = math.dist(p,q)
                    if flow >= 0:
                        graph[p][q] = length
                    if flow <= 0:
                        graph[q][p] = length
                    if underground:
                        covered.update(((p,q),(q,p)))
                    elif t['highway'] in ('residential','unclassified','tertiary','secondary','living_street'):
                        access.update((p,q))
                    p = q
    # Snap only to the connected street system, not isolated apartment loops.
    seed = max(graph,key=lambda p:len(graph[p]))
    connected = shortest(graph,[(0,seed)])
    assert len(connected) > len(graph)*.5
    public = sorted(access.intersection(connected))
    def snap(p):
        return min(public,key=lambda q: math.dist(p,q))
    origins = []
    for i,(name,x,z) in enumerate(ORIGINS):
        point = snap((x,z))
        print(name, point, 'snap', round(math.dist((x,z),point)), 'm')
        origins.append((i,point))
    trees = [shortest(graph,origins[:4]),shortest(graph,origins[4:])]
    eligible = trees[0].keys() & trees[1].keys()
    links, keep = {}, set()
    for k,(way,width,_,_,name,xy) in enumerate(streets['roads']):
        if width < 5.8 or way not in way_flow:
            continue
        points = list(zip(xy[::2],xy[1::2]))
        anchors = [(index,p) for index,p in enumerate(points) if p in eligible]
        if anchors:
            links[k] = (way_flow[way],anchors)
            keep.update(p for index,p in anchors)
    bridge = streets['bridge']
    surface = sorted(p for p in eligible if any((p,q) not in covered for q in graph[p]))
    approaches = [(k,min(surface,key=lambda p: math.dist(p,bridge[k][::2])))
                  for k in (0,len(bridge)-1)]
    links[-1] = (0,approaches)
    for k,p in approaches:
        print('Bridge connection', k, p, 'gap', round(math.dist(p,bridge[k][::2])))
        keep.add(p)
    # Prune subtrees that cannot contribute to any playable destination.
    needed = []
    for tree in trees:
        seen = set()
        for p in keep:
            while p is not None and p not in seen:
                seen.add(p)
                p = tree[p][2]
        needed.append(seen)
    nodes = sorted(set.union(*needed))
    ids = {p:i for i,p in enumerate(nodes)}
    routes = []
    for tree,seen in zip(trees,needed):
        rows = []
        for p in nodes:
            if p in seen:
                dist,station,prev = tree[p]
                # Fourth field marks an incoming below-ground edge. Omit it
                # for surface traffic so the common rows stay compact.
                row = [dist,station,ids.get(prev,-1)]
                if (prev,p) in covered:
                    row.append(1)
                rows.append(row)
            else:
                rows.append([])
        routes.append(rows)
    data = dict(names=[s[0] for s in ORIGINS], points=nodes, routes=routes,
                links={k:[flow,[[index,ids[p]] for index,p in anchors]]
                       for k,(flow,anchors) in links.items()})
    verify_routes(graph,origins,data)
    write_json(OUT/'dispatch.json',data)
    print('Graph',len(graph),'connected',len(connected),'stored',len(nodes),'roads',len(links))
    print('Road vertices by origin', Counter(ORIGINS[t[p][1]][0] for t in trees for p in keep))
    for p in ((-1680,419), (1600,-600), (-1800,-1400),(-2600,1700)):
        v = min(keep,key=lambda q:math.dist(p,q))
        print(p, [(ORIGINS[tree[v][1]][0],tree[v][0]) for tree in trees])


if __name__ == '__main__':
    build()
