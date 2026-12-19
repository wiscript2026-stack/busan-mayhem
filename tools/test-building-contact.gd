extends SceneTree

# Optional survey of the map's real Jolt collision shapes. Leave the normal
# movement loop off so each sweep begins with the same full-speed velocity.
const Game = preload("res://game/simulation.gd")
const Sound = preload("res://game/sound.gd")
var sim := Game.new()
var shape := PhysicsShapeQueryParameters3D.new()
var walls := 0
var roofs := 0
var missing_roofs := 0
var misses := 0
var glided := false

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var audio := Sound.new()
	root.add_child(audio)
	audio.setup(true)
	root.add_child(sim)
	sim.setup(audio,{"hour":0,"quality":0,"third_person":true,"shake":false},true)
	await physics_frame
	await physics_frame
	shape.shape=sim.body.get_child(0).shape
	shape.margin=.015
	shape.collision_mask=1
	for building in sim.city.houses:
		check_roof(building)
		if building.full>=3.: check_wall(building)
	print("Buildings=",sim.city.houses.size()," walls tested=",walls," roofs tested=",roofs,
		" misses=",misses," invalid roofs=",missing_roofs," glancing slide=",glided)
	quit(0 if walls>0 and roofs>0 and misses==0 and glided and missing_roofs==0 else 1)

# Some lots abut each other, overlap or sit under bridges. Skip a test if
# the capsule would start inside geometry or another surface blocks the path.
func clear_start(start: Vector3) -> bool:
	shape.transform=Transform3D(Basis.IDENTITY,start+Vector3.UP*.957)
	return sim.get_world_3d().direct_space_state.intersect_shape(shape,1).is_empty()

func check_wall(building) -> void:
	var poly: PackedVector2Array=building.footprint
	var index := 0
	for i in poly.size():
		if poly[i].distance_squared_to(poly[i-1])>poly[index].distance_squared_to(poly[index-1]):index=i
	var edge := poly[index]-poly[index-1]
	if edge.length()<2.:return
	var center := (poly[index]+poly[index-1])*.5
	var wall: Vector3=building.start+Vector3(center.x,-.92,center.y)
	var normal := Vector3(edge.y,0,-edge.x).normalized()
	var start := wall+normal*1.66
	var sight := sim.cast(start+Vector3.UP*.96,wall+Vector3.UP*.96-normal*.1,1)
	if sight.found and (sight.target!=building or absf((sight.point-wall).dot(normal))>.03):return
	if not clear_start(start):return
	walls+=1
	sim.body.position=start
	sim.body.velocity=-normal*162.
	sim._fly(1./60.)
	if (sim.body.position-wall).dot(normal)<.4:
		misses+=1
		if misses<=5:push_error("Wall miss at %s, GIS %s"%[wall,building.geo_id])
	if building.geo_id==92826 and building.start.x< -1600:
		var tangent := Vector3(-normal.z,0,normal.x)
		sim.body.position=start
		sim.body.velocity=(-normal+tangent).normalized()*162.
		sim._fly(1./60.)
		var slide := sim.body.position-wall
		glided=slide.dot(normal)>.43 and slide.dot(tangent)>1.55

func check_roof(building) -> void:
	# The center of the bounding box can lie outside a concave building.
	# Choose an interior point on the largest roof triangle instead.
	var poly: PackedVector2Array=building.footprint
	var indices := Geometry2D.triangulate_polygon(poly)
	if indices.is_empty():
		missing_roofs+=1
		return
	var center := Vector2.ZERO
	var largest := 0.
	for i in range(0,indices.size(),3):
		var a := poly[indices[i]]
		var b := poly[indices[i+1]]
		var c := poly[indices[i+2]]
		var area := absf((b-a).cross(c-a))
		if area>largest:
			largest=area
			center=(a+b+c)/3.
	var roof: Vector3=building.start+Vector3(center.x,building.full*.5,center.y)
	var start := roof+Vector3.UP*1.2
	var sight := sim.cast(start,roof-Vector3.UP*.1,1)
	if sight.found and sight.target!=building:return
	if not clear_start(start):return
	roofs+=1
	sim.body.position=start
	sim.body.velocity=Vector3.DOWN*(162.*.86)
	sim._fly(1./60.)
	if sim.body.position.y<roof.y-.05:
		misses+=1
		if misses<=5:push_error("Roof miss at %s, GIS %s"%[roof,building.geo_id])
