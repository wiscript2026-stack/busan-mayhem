extends StaticBody3D

const Draw = preload("res://game/batches.gd")
const SOURCE := ["건축물대장 높이","등록 층수 환산","OSM 높이","OSM 층수 환산","위성 기반 추정","연면적 추정","주변 건물 추정"]

var kind: String
var part: Draw.Piece
var size: Vector3
var start: Vector3
var full: float
var live := true
var layer := 1
var tint := Color("#909aa6")
var speed := 0.0
var panic := 0.0
var route: Curve3D
var progress := 0.
var lane := 0.
var on_bridge := false
var parent_pier := 0
var cost := 300
var map_id := 0
var base_y := 0.
var foundation_depth := .32
var geo_id := 0
var height_source := 0
var known_floors := false
var level_count := 0
var skin := 0.
var footprint: PackedVector2Array
var blocks: Node3D
var hull: CollisionShape3D

func setup(type: String, center: Vector3, dimensions: Vector3, solid: bool) -> void:
	part=Draw.Piece.new()
	kind=type
	start=center
	full=dimensions.y
	position=center
	size=dimensions
	var shape := BoxShape3D.new()
	shape.size=size
	var c := CollisionShape3D.new()
	c.shape=shape
	layer=1 if solid else 2
	collision_layer=layer
	collision_mask=0
	add_child(c)

func create_hull() -> void:
	if not hull:
		hull=CollisionShape3D.new()
		add_child(hull)
	var faces := PackedVector3Array()
	var bottom := -size.y*.5-foundation_depth
	var top := size.y*.5
	var idx := Geometry2D.triangulate_polygon(footprint)
	var n := footprint.size()
	faces.resize(n*6+idx.size()*2)
	for i in n:
		var p := footprint[i]
		var q := footprint[(i+1)%n]
		var j := i*6
		faces[j]=Vector3(p.x,bottom,p.y)
		faces[j+1]=Vector3(q.x,bottom,q.y)
		faces[j+2]=Vector3(q.x,top,q.y)
		faces[j+3]=faces[j]
		faces[j+4]=faces[j+2]
		faces[j+5]=Vector3(p.x,top,p.y)
	for i in idx.size():
		var p := footprint[idx[i]]
		faces[n*6+i]=Vector3(p.x,top,p.y)
		faces[faces.size()-1-i]=Vector3(p.x,bottom,p.y)
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision=true
	shape.set_faces(faces)
	hull.shape=shape

func distance_to(p: Vector3) -> float:
	var local := to_local(p)
	if map_id==0:return local.distance_to(local.clamp(-size*.5,size*.5))
	var xy := Vector2(local.x,local.z)
	var v := maxf(0.,absf(local.y)-size.y*.5)
	if Geometry2D.is_point_in_polygon(xy,footprint):return v
	var d := INF
	for j in footprint.size():
		var closest := Geometry2D.get_closest_point_to_segment(xy,footprint[j],footprint[(j+1)%footprint.size()])
		d=minf(d,xy.distance_squared_to(closest))
	return sqrt(d+v*v)

func remove() -> void:
	live=false
	collision_layer=0

func trim(new_height: float) -> void:
	var offset := (size.y-new_height)*.5
	size.y=new_height
	if new_height<.01:
		remove()
		if part:part.hide()
		hide()
	else:
		position.y=base_y+new_height*.5
		if part and new_height<4.7: part.hide()
		for child in get_children():
			if child is Label3D:
				child.visible=new_height>=4.7
				child.position.y+=offset
		create_hull()
	blocks.stamp(self)

func restore() -> void:
	live=true
	show()
	panic=0.
	collision_layer=layer
	var offset := position.y-start.y
	position=start
	size.y=full
	if map_id:
		create_hull()
		if part:part.move(Transform3D.IDENTITY)
		for child in get_children():
			if child is Label3D:
				child.show()
				child.position.y+=offset
		return
	part.move(transform if speed!=0.0 else Transform3D.IDENTITY)
