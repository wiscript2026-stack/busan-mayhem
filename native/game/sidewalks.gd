extends RefCounted

const Target = preload("res://game/target.gd")
const Terrain = preload("res://game/terrain.gd")
const CELL := 112.

class Entrance:
	var house: Target
	var normal: Vector3
	var threshold: Vector3
	var along: float
	var travel: float
	var axes: Basis
	var open := 0.
	var hold := 0.
	var reserved := false
	var shop := false

	func usable() -> bool:
		return house.live and house.size.y>=4.7

	func clear() -> void:
		open=0.
		hold=0.
		reserved=false

class Route:
	var index := 0
	var client := -1
	var curve := Curve3D.new()
	var length := 0.
	var tier: int
	var center: Vector3
	var doors: Array[Entrance]=[]
	var distance := 0.

	func setup(data: Array, houses: Array[Target]) -> void:
		tier=int(data[0])
		var coords: Array=data[1]
		curve.bake_interval=1.5
		for j in range(0,coords.size(),2):
			curve.add_point(Vector3(coords[j],0.,coords[j+1]))
		length=curve.get_baked_length()
		center=curve.sample_baked(length*.5)
		center.y=Terrain.height(center.x,center.z)
		for row in data[2]:
			var d := Entrance.new()
			d.house=houses[int(row[0])-1]
			d.along=minf(length,row[1])
			d.normal=Vector3(row[4],0,row[5]).normalized()
			d.shop=row[6]>0
			d.threshold=Vector3(row[2],0,row[3])+d.normal*(.19 if d.shop else .04)
			d.travel=curve.sample_baked(d.along).distance_to(d.threshold)
			d.threshold.y=d.house.base_y
			d.axes=Basis(Vector3.UP.cross(d.normal),Vector3.UP,d.normal)
			doors.append(d)

	func direction(at: float) -> Vector3:
		return (curve.sample_baked(at+.45)-curve.sample_baked(at-.45)).normalized()

	func point(at: float, lane: float) -> Vector3:
		var pos := curve.sample_baked(at)+direction(at).cross(Vector3.UP)*lane
		pos.y=Terrain.height(pos.x,pos.z)
		return pos

var cells := {}
var count := 0
var entrance_count := 0

func setup(houses: Array[Target]) -> void:
	var data: Array=JSON.parse_string(FileAccess.get_file_as_string("res://map/walkways.json"))
	for row in data:
		var route := Route.new()
		route.index=count
		route.setup(row,houses)
		var cell := Vector2i(floori(route.center.x/CELL),floori(route.center.z/CELL))
		if not cells.has(cell):cells[cell]=[]
		cells[cell].append(route)
		count+=1
		entrance_count+=route.doors.size()
	print("Sidewalks ",count," entrances ",entrance_count)

func nearby(at: Vector3,radius: float) -> Array[Route]:
	var result: Array[Route]=[]
	var reach := radius+57.
	for x in range(floori((at.x-reach)/CELL),floori((at.x+reach)/CELL)+1):
		for z in range(floori((at.z-reach)/CELL),floori((at.z+reach)/CELL)+1):
			for r: Route in cells.get(Vector2i(x,z),[]):
				var distance := r.center.distance_to(at)
				if distance>radius+r.length*.51:continue
				r.distance=distance
				result.append(r)
	result.sort_custom(func(a,b):return a.distance<b.distance)
	return result
