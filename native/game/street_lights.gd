extends Node3D

# Pool only the local lights. Distant fittings still use emissive materials.
const Target = preload("res://game/target.gd")
const LIMIT := [0,12,30]
const TILE := 100.
var cells := {}
var pool: Array[OmniLight3D] = []
var active: Array = []
var last := Vector3.INF
var band := -1
var budget := 0

func add_fixture(owner_piece: Target, point: Vector3, shop := false) -> void:
	var key := Vector2i(floori(point.x/TILE),floori(point.z/TILE))
	if not cells.has(key): cells[key]=[]
	cells[key].append([owner_piece,point,shop])

func setup() -> void:
	for i in LIMIT[2]:
		var lamp := OmniLight3D.new()
		lamp.hide()
		lamp.light_specular=.19
		lamp.omni_attenuation=1.28
		add_child(lamp)
		pool.append(lamp)

func update_at(point: Vector3, hour: int, quality: int) -> void:
	var count: int=LIMIT[quality] if hour!=0 else 0
	var moved := point.distance_squared_to(last)>25.
	var refresh := moved or band!=hour or budget!=count
	if not refresh:
		for e in active:
			if not e[0].live or e[0].size.y<4.7:
				refresh=true
				break
	if not refresh:return
	band=hour
	budget=count
	last=point
	for i in active.size(): pool[i].hide()
	active.clear()
	if count==0:return
	var key := Vector2i(floori(point.x/TILE),floori(point.z/TILE))
	var near: Array = []
	for dx in range(-1,2):
		for dz in range(-1,2):
			for e in cells.get(key+Vector2i(dx,dz),[]):
				if e[0].live and e[0].size.y>=4.7 and point.distance_squared_to(e[1])<10000.:
					near.append(e)
	near.sort_custom(func(a,b): return point.distance_squared_to(a[1])<point.distance_squared_to(b[1]))
	for i in mini(count,near.size()):
		var e: Array=near[i]
		var lamp := pool[i]
		lamp.position=e[1]
		lamp.light_color=Color("#ffba72" if e[2] else "#ffedc7")
		lamp.omni_range=9.5 if e[2] else 19.
		lamp.light_energy=(4.5 if e[2] else 17.)*(1. if hour==2 else .23)*(1.-smoothstep(65.,100.,point.distance_to(e[1])))
		lamp.show()
		active.append(e)
