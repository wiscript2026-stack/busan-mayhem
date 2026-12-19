extends RefCounted

const Terrain = preload("res://game/terrain.gd")
const GRID := 128.
const MAX_DISTANCE := 134.

class Road:
	var line: Curve3D
	var width: float
	var flow: int
	var anchors: Array[Vector2] = [] # baked offset and routing vertex
	var bridge: bool
	var length: float

	func pose(at: float, heading: float, lane: float) -> Transform3D:
		var f := (line.sample_baked(at+1.5)-line.sample_baked(at-1.5)).normalized()*heading
		var side := f.cross(Vector3.UP).normalized()
		var p := line.sample_baked(at)+side*lane
		if not bridge:p.y=maxf(0.,Terrain.height(p.x,p.z))
		return Transform3D(Basis(f,side.cross(f),side),p+Vector3.UP*.045)

class Trip:
	var road: Road
	var heading: float
	var lane: float
	var start: float
	var stop: float
	var destination: Vector3
	var scene: Vector3
	var origin: String
	var path := Curve3D.new()
	var tunnel_limits := PackedFloat32Array()
	var approach: float
	var meters: float

	func underground(travel: float) -> bool:
		return travel<approach and tunnel_limits.bsearch(travel,false)%2==1

	func pose(travel: float) -> Transform3D:
		if travel>=approach:
			return road.pose(start+(travel-approach)*heading,heading,lane)
		var p := path.sample_baked(travel)
		var f := path.sample_baked(travel+2.4)-path.sample_baked(travel-2.4)
		f.y=0.
		f=f.normalized()
		# Ease the turn into the selected parking lane at the last junction.
		if approach-travel<4.:
			var end := road.pose(start,heading,lane).basis.x
			end.y=0.
			f=f.rotated(Vector3.UP,f.signed_angle_to(end,Vector3.UP)*smoothstep(approach-4.,approach,travel))
		var side := f.cross(Vector3.UP)
		p+=side*lerpf(1.12,lane,smoothstep(approach-16.,approach,travel))
		p.y=maxf(0.,Terrain.height(p.x,p.z))+.045
		return Transform3D(Basis(f,Vector3.UP,side),p)

var cells := {}
var network: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://map/dispatch.json"))

func register(line: Curve3D, width: float, index: int) -> void:
	var link: Array=network.links.get(str(index),[])
	if link.is_empty():return
	var road := Road.new()
	road.length=line.get_baked_length()
	if road.length<28.:return
	road.line=line
	road.width=width
	road.flow=int(link[0])
	road.bridge=index==-1
	var offset := 0.
	var k := 0
	for pair in link[1]:
		while k<int(pair[0]):
			offset+=line.get_point_position(k).distance_to(line.get_point_position(k+1))
			k+=1
		road.anchors.append(Vector2(offset,pair[1]))
	var last := Vector2i(-999,-999)
	for s in range(0,ceili(road.length)+32,32):
		var point := line.sample_baked(s)
		var cell := Vector2i(floori(point.x/GRID),floori(point.z/GRID))
		if cell==last:continue
		last=cell
		if not cells.has(cell):cells[cell]=[]
		cells[cell].append(road)

func _near(at: Vector3) -> Array:
	var result := {}
	var reach := MAX_DISTANCE+32.
	for x in range(floori((at.x-reach)/GRID),floori((at.x+reach)/GRID)+1):
		for z in range(floori((at.z-reach)/GRID),floori((at.z+reach)/GRID)+1):
			for road in cells.get(Vector2i(x,z),[]):result[road]=true
	return result.keys()

func intact(city, a: float, b: float) -> bool:
	for i in range(maxi(0,int(minf(a,b)/25.)),mini(city.decks.size(),int(maxf(a,b)/25.)+1)):
		if not city.decks[i].live:return false
	return true

func _conflict(others: Array, road: Road, sign_dir: float, start: float, end: float, pos: Vector3) -> bool:
	for v in others:
		if not v.target.live or not v.trip:continue
		var t: Trip=v.trip
		if t.destination.distance_squared_to(pos)<11.*11.:return true
		if t.road==road and t.heading==sign_dir:
			# Never drive through another unit's parking spot or start on it.
			var gap := sign_dir*(t.stop-end)
			if gap<0. and (t.stop-start)*sign_dir> -9.:return true
			if v.target.route==road.line and absf(start-v.target.progress)<10.:return true
	return false

# Select a reachable entry on this street in the legal direction of travel.
# The predecessor tree contains the winning depot and network distance at
# every junction. Include the final partial block in the comparison.
func _entry(tree: Array, road: Road, stop: float, dir: float, city) -> Vector2:
	var best := Vector2(0.,-1.)
	var cost := INF
	for anchor in road.anchors:
		var tail := (stop-anchor.x)*dir
		if tail<0.:continue
		var row: Array=tree[int(anchor.y)]
		var distance: float=row[0]+tail
		if distance>=cost:continue
		if not road.bridge and row[2]>=0.:
			# Don't drive past the stop and reverse across the centre line.
			# A candidate on the opposite curb can use that approach instead.
			var previous: Array=network.points[int(row[2])]
			var joint: Array=network.points[int(anchor.y)]
			var incoming := Vector2(joint[0]-previous[0],joint[1]-previous[1]).normalized()
			var along := road.line.sample_baked(anchor.x+dir*2.)-road.line.sample_baked(anchor.x)
			if incoming.dot(Vector2(along.x,along.z).normalized())<-.87:continue
		if road.bridge:
			if not intact(city,anchor.x,stop):continue
			var p: Array=network.points[int(anchor.y)]
			var end := road.line.sample_baked(anchor.x)
			distance+=Vector2(end.x-p[0],end.z-p[1]).length()
			if distance>=cost:continue
		best=anchor
		cost=distance
	return best

func _connect(trip: Trip, tree: Array, node: int) -> void:
	var route := PackedVector3Array()
	var incoming := PackedByteArray()
	trip.origin=network.names[int(tree[node][1])]
	while node>=0:
		var p: Array=network.points[node]
		route.append(Vector3(p[0],0.,p[1]))
		incoming.append(int(tree[node].size()>3))
		node=int(tree[node][2])
	route.reverse()
	incoming.reverse()
	var covered := 0
	var distance := 0.
	for i in range(1,route.size()):
		if incoming[i]!=covered:
			trip.tunnel_limits.append(distance)
			covered=incoming[i]
		distance+=route[i-1].distance_to(route[i])
	if covered:trip.tunnel_limits.append(distance)
	var join := trip.road.line.sample_baked(trip.start)
	join.y=0.
	if route[-1].distance_to(join)>.1:route.append(join)
	trip.path.bake_interval=2.
	for p in route:trip.path.add_point(p)
	trip.approach=trip.path.get_baked_length()
	trip.meters=trip.approach+absf(trip.stop-trip.start)

# Use actual traffic curves for parking. A clear view and space to unload
# matter here. Dispatch distance is measured to this vehicle's stop.
func plan(sim, at: Vector3, role: int, others: Array) -> Trip:
	var tree: Array=network.routes[0 if role==0 else 1]
	var best: Trip
	var node := -1
	var best_cost := INF
	var stand: float=[15.,24.,43.][role]
	var run: float=[66.,73.,78.][role]
	var ground := Vector3(at.x,maxf(0.,Terrain.height(at.x,at.z)),at.z)
	for road: Road in _near(at):
		var nearest := road.line.get_closest_offset(at if road.bridge else ground)
		var center := road.line.sample_baked(nearest)
		if (center-ground).length_squared()>MAX_DISTANCE*MAX_DISTANCE:continue
		for dir: float in [1.,-1.]:
			if road.flow*dir<0.:continue
			var lane := clampf(road.width*.245,1.54,3.9)
			if road.bridge:lane=4.9
			for offset: float in [stand,stand+16.,-stand]:
				var stop := clampf(nearest-offset*dir,5.,road.length-5.)
				var start := clampf(stop-run*dir,4.,road.length-4.)
				var travel := absf(stop-start)
				if travel<18.:continue
				var pos := road.pose(stop,dir,lane).origin
				var distance := Vector2(pos.x-at.x,pos.z-at.z).length()
				if distance<10. or distance>MAX_DISTANCE:continue
				var cost := absf(distance-stand)+.46*(run-travel)+absf(offset-stand)*.16
				if road.width<7. and role>0:cost+=12.
				if cost>=best_cost:continue
				if _conflict(others,road,dir,start,stop,pos):continue
				var anchor := _entry(tree,road,stop,dir,sim.city)
				if anchor.y<0.:continue
				var route_distance: float=tree[int(anchor.y)][0]+absf(stop-anchor.x)
				cost+=route_distance*.015
				var eye := pos+Vector3.UP*(2.32 if role==2 else 1.45)
				if sim.cast(eye,at,1).found:cost+=67. if role==2 else 27.
				if cost>=best_cost:continue
				var entry := road.pose(start,dir,lane).origin
				if entry.distance_squared_to(at)<17.*17.:continue
				if not road.bridge and (Terrain.height(entry.x,entry.z)<-.5 or Terrain.height(pos.x,pos.z)<-.5):continue
				best_cost=cost
				best=Trip.new()
				best.road=road
				best.heading=dir
				best.lane=lane
				node=int(anchor.y)
				best.start=anchor.x
				best.scene=at
				best.stop=stop
				best.destination=pos
	if best:_connect(best,tree,node)
	return best
