extends Node3D

# The map compiler listens while the ground-floor meshes are assembled.
signal shop_door(map_id: int, at: Vector3, normal: Vector3)

const Coast = preload("res://game/coast.gd")
const Draw = preload("res://game/batches.gd")
const Target = preload("res://game/target.gd")
const Bridge = preload("res://game/bridge.gd")
const Response = preload("res://game/response.gd")
const Storefronts = preload("res://game/storefronts.gd")
const Promenade = preload("res://game/promenade.gd")

const PAINT = ["ff683a","efefea","0082b4","e2e3f5","25364d","e9a12b","bd3443","fffdf6"]
const Blocks = preload("res://game/blocks.gd")
var illumination := preload("res://game/street_lights.gd").new()
const STEEL = Color("#526271")
const WHITE = Color("#f9f7f0")
const YELLOW = Color("#ffb523")

var rng := RandomNumberGenerator.new()
var b := Draw.new()
var response := Response.new()
var army := Response.new()
var houses: Array[Target] = []
var bridge: Array[Target] = []
var decks: Array[Target] = []
var traffic: Array[Target] = []
var props: Array[Target] = []
var targets: Array[Target] = []
var water_body: StaticBody3D

var blocks := Blocks.new()
var streets: Dictionary
var road_names: Dictionary = {}
var dispatch_roads := preload("res://game/dispatch_roads.gd").new()
var coast: Coast
var main_span := 0
var static_count := 0
var lots: Dictionary = {}
var max_extent := 0.

func create(world: Coast) -> void:
	coast=world
	rng.seed=123768
	add_child(b)
	b.setup(coast)
	water_body=_ground_box(Vector3(0,Coast.SEA-2,0),Vector3(6100,4,4750))
	add_child(blocks)
	blocks.setup(self,world)
	static_count=houses.size()
	for o in houses:
		var tile := Vector2i(floori(o.start.x/155.),floori(o.start.z/155.))
		if not lots.has(tile):lots[tile]=[]
		lots[tile].append(o)
		max_extent=maxf(max_extent,maxf(o.size.x,o.size.z)*.5)
	streets=JSON.parse_string(FileAccess.get_file_as_string("res://map/streets.json"))
	main_span=int(streets.center)
	Bridge.build(self,streets.bridge,main_span)
	add_child(illumination)
	illumination.setup()
	_roads()
	Storefronts.new().build(self)
	_seaside()
	response.setup(self)
	army.setup(self,true)
	b.finish()
	response.craft.part.move(response.craft.transform)
	army.craft.part.move(army.craft.transform)
	for car in traffic: car.part.move(car.transform)
	print("Suyeong Bay | buildings=%d bridge=%d traffic=%d props=%d roads=%.2f km"%[houses.size(),bridge.size(),traffic.size(),props.size(),streets.km])

func pick(options: Array) -> String:
	return options[rng.randi_range(0,options.size()-1)]

func target(kind: String, center: Vector3, dimensions: Vector3, solid := true) -> Target:
	var o := Target.new()
	o.setup(kind,center,dimensions,solid)
	add_child(o)
	targets.append(o)
	if kind == "deck": decks.append(o)
	match kind:
		"house": houses.append(o)
		"car","boat": traffic.append(o)
		"prop": props.append(o)
		_: bridge.append(o)
	return o

func _ground_box(mid: Vector3, dims: Vector3, tilt := 0.0) -> StaticBody3D:
	var obj := StaticBody3D.new()
	var shape := BoxShape3D.new()
	shape.size = dims
	var hitbox := CollisionShape3D.new()
	hitbox.shape = shape
	obj.add_child(hitbox)
	obj.position = mid
	obj.rotation.x = tilt
	obj.collision_mask = 0
	add_child(obj)
	return obj

func _tree(x: float,z: float,k: float,street_tree := false) -> void:
	var y := Coast.height(x,z)
	if y<-.25:return
	var o := target("prop",Vector3(x,y+2.7*k,z),Vector3(2.24,5.4*k,2.24),false)
	o.cost = 30
	o.tint = Color(pick(["397047","678246","475e35","44845a","52753e","79944c"]))
	b.box(o.part,x,y+1.68*k,z,.254*k,3.5*k,.254*k,Color("#584837"),"wheel")
	if street_tree:
		b.box(o.part,x,y+.009,z,1.21,.046,1.21,Color("#343434"),"trim")
		for i in range(-5,6):
			b.box(o.part,x+i*.103,y+.033,z,.033,.036,1.16,Color("#525153"),"trim")
	for j in 4:
		var a := j*2.27
		var q := k*rng.randf_range(2.31,3.64)
		b.beam(o.part,Vector3(x,y+1.95*k,z),Vector3(x+sin(a)*k,y+(3.55+.39*j)*k,z+cos(a)*k),.125*k,Color("#594833"))
		b.box(o.part,x+sin(a)*k,y+(3.7+.39*j)*k,z+cos(a)*k,q,q*1.16,q,o.tint,"tree",Basis(Vector3.UP,a))

func _car(path: Curve3D,fraction: float,s: int,lane: float,deck := false,boat := false) -> void:
	var bus := not boat and rng.randf()<.14
	var tint := WHITE if boat else Color("#168ad9") if bus else Color(pick(PAINT))
	var length := 10.0 if boat else 8.4 if bus else 4.33
	var h := 2.54 if boat else 2.9 if bus else 1.62
	var o := target("boat" if boat else "car",Vector3.ZERO,Vector3(length,h,3.5 if boat else 2.0),false)
	o.route=path
	o.progress=fraction*path.get_baked_length()
	o.on_bridge=deck
	o.speed=s*rng.randf_range(4,8) if boat else s*rng.randf_range(10,19)
	o.lane=lane
	_position(o)
	o.start=o.position
	o.tint=tint
	o.cost=290 if boat else 160
	var g := o.part
	var k := -h*.5
	if boat:
		b.box(g,0,.31+k,0,length,1.1,3.6,WHITE,"traffic")
		b.box(g,-1,1.43+k,0,5.24,1.16,2.8,Color("#134661"),"traffic")
		b.box(g,-1,2.1+k,0,6,.35,3,WHITE,"traffic")
		b.box(g,-1,3.2+k,0,.14,2.54,.14,WHITE,"traffic")
		for side in [-1,1]:
			b.box(g,-7,k+.12,side*1.68,6,.046,.38,Color("#cef7ff"),"traffic",Basis(Vector3.UP,side*.14))
	else:
		b.put(g,"bus" if bus else "sedan",Vector3(0,k,0),Vector3.ONE,tint)


func _position(o: Target) -> void:
	var p := o.route.sample_baked(o.progress)
	var fwd := o.route.sample_baked(o.progress+.36)-o.route.sample_baked(o.progress-.36)
	if fwd.length_squared()<.00001:return
	fwd=fwd.normalized()*signf(o.speed)
	var right := fwd.cross(Vector3.UP).normalized()
	o.basis=Basis(fwd,right.cross(fwd),right)
	var center := p+right*o.lane
	if not o.on_bridge and o.kind=="car":center.y=maxf(0.,Coast.height(center.x,center.z))
	o.position=center+Vector3.UP*(o.size.y*.5+.027)

func _roads() -> void:
	var path := Curve3D.new()
	for p in streets.bridge:path.add_point(Vector3(p[0],p[1],p[2]))
	dispatch_roads.register(path,21.5,-1)
	for k in 86:
		_car(path,(k+rng.randf()*.57)/86.,1 if k%2 else -1,2.52 if k%3 else 7.33,true)
	for r in streets.crossings:
		var curve: Array=r[1]
		for j in range(2,curve.size(),2):
			var a := Vector3(curve[j-2],-.52,curve[j-1])
			var c := Vector3(curve[j],-.52,curve[j+1])
			var fwd := (c-a).normalized()
			var basis3 := Basis(fwd,Vector3.UP,fwd.cross(Vector3.UP))
			var dims := Vector3(a.distance_to(c)+.46,1.08,r[0])
			b.put(null,"road",(a+c)*.5,dims,WHITE,basis3)
			var ground := _ground_box((a+c)*.5,dims)
			ground.basis=basis3
	for index in streets.roads.size():
		var item: Array=streets.roads[index]
		var w: float=item[1]
		if w<5.8:continue
		var pts: Array=item[5]
		var road := Curve3D.new()
		for j in range(0,pts.size(),2):
			road.add_point(Vector3(pts[j],maxf(0.,Coast.height(pts[j],pts[j+1])),pts[j+1]))
		var length := road.get_baked_length()
		if length<14.:continue
		dispatch_roads.register(road,w,index)
		if item[4]!="":
			for d in range(0,int(length),24):
				var p := road.sample_baked(d)
				var cell := Vector2i(floori(p.x/80),floori(p.z/80))
				if not road_names.has(cell):road_names[cell]=[]
				road_names[cell].append([Vector2(p.x,p.z),item[4]])
		if length>80. and (w>7.5 or item[4]=="광안해변로"):
			var cars := clampi(int(length/63),2,20) if item[4]=="광안해변로" else clampi(int(length/150),1,4)
			for k in cars:
				if traffic.size()>=420 and item[4]!="광안해변로":break
				_car(road,(k+rng.randf())/cars,1 if item[3]==1 or rng.randf()>.5 else -1,w*.209)
		if w<7. and item[4]!="광안해변로":continue
		if item[4]=="광안해변로": Promenade.build(self,road,w)
		for k in range(4,int(length)-3,10):
			var a := road.sample_baked(k-2.)
			var c := road.sample_baked(k+2.)
			var p := (a+c)*.5
			var fwd := (c-a).normalized()
			var side := fwd.cross(Vector3.UP).normalized()
			if side.length_squared()<.5:continue
			var basis3 := Basis(fwd,side.cross(fwd),side)
			if p.y<.1 and Coast.height(p.x,p.z)<-.5:continue
			p.y+=.011 if item[4]=="광안해변로" else .038
			var waterfront: bool=item[4]=="광안해변로"
			if not item[3]:
				b.put(null,"paint",p,Vector3(10.04 if waterfront else 4.5,.035,.16),YELLOW,basis3)
			if waterfront:
				for dir: int in [-1,1]:
					b.put(null,"paint",p+side*(w*.446*dir),Vector3(10.08,.04,.105),WHITE,basis3)
				if k%20==14:
					var place := p+side*(w*.5+1.1)
					_tree(place.x,place.z,rng.randf_range(.92,1.32),true)
				if k%40==24:
					var seat := p+side*(w*.5+1.4)
					var bench := target("prop",seat+Vector3.UP*.42,Vector3(2.3,.84,.71),false)
					for t in 4:
						b.put(bench.part,"solid",seat+side*(.16*t-.23)+Vector3.UP*.38,Vector3(2.17,.12,.144),Color("#975e3b"),basis3)
					for u: int in [-1,1]:
						b.put(bench.part,"solid",seat+fwd*(.84*u)+Vector3.UP*.18,Vector3(.145,.42,.61),STEEL,basis3)
						b.put(bench.part,"solid",seat+fwd*(.84*u)-side*.238+Vector3.UP*.6,Vector3(.095,.56,.078),STEEL,basis3)
					for t in 3:
						b.put(bench.part,"solid",seat-side*.267+Vector3.UP*(.552+.132*t),Vector3(2.17,.107,.06),Color("#854630"),basis3)
			if w>10.:
				for s in [-1,1]:
					b.put(null,"paint",p+side*(s*w*.248),Vector3(4.,.025,.13),WHITE,basis3)
			if k%40==4 and (w>12. or item[4]=="광안해변로"):
				var root := p+side*(w*.5+1.)
				root.y=Coast.height(root.x,root.z)
				if root.y<-.2:continue
				var pole := target("prop",root+Vector3.UP*4.,Vector3(.62,8,.62),false)
				pole.cost=20
				var top := root+Vector3.UP*8.
				illumination.add_fixture(pole,top-side*2.-Vector3.UP*.34)
				Promenade.lantern(b,pole.part,root,basis3)
			if k%40==24 and w>9.5:
				var tree := p-side*(w*.5+1.)
				_tree(tree.x,tree.z,rng.randf_range(.75,1.41))
	for coords in streets.zebra:
		var a := Vector3(coords[0],0,coords[1])
		var z := Vector3(coords[-2],0,coords[-1])
		var front := (z-a).normalized()
		if a.distance_to(z)<3. or a.distance_to(z)>58.:continue
		var basis3 := Basis(front,Vector3.UP,front.cross(Vector3.UP))
		for j in range(1,int(a.distance_to(z))):
			var step := a+front*j
			step.y=Coast.height(step.x,step.z)+.022
			b.put(null,"paint",step,Vector3(.47,.028,3.2),WHITE,basis3)

func _seaside() -> void:
	var cover := coast.terrain.cover
	for i in 10000:
		var u := rng.randi_range(1,5598)
		var v := rng.randi_range(1,4298)
		var data := cover.get_pixel(u,v)
		if data.g>.5 and data.r<.1:
			_tree(u-2800,v-2150,rng.randf_range(.96,1.81))
	var beach_rng := RandomNumberGenerator.new()
	beach_rng.seed=386502
	for z in range(-215,711,12):
		var width := 0
		var left := 0
		for x in range(-1840,-930):
			if cover.get_pixel(x+2800,z+2150).b>.6:
				if not width:left=x
				width+=1
		if width<22:continue
		var row := beach_rng.randf_range(.22,.39)
		var stagger := beach_rng.randf_range(-2.3,2.3)
		for j in beach_rng.randi_range(1,3):
			var x := left+width*row+j*beach_rng.randf_range(4.7,5.27)
			var south := z+stagger+beach_rng.randf_range(-1.38,1.38)
			var at := Vector3(x,Coast.height(x,south),south)
			if at.y<-.04 or cover.get_pixel(roundi(x)+2800,roundi(south)+2150).b<.5:continue
			var shade := Color(["d0563d","de992c","0b899c","375e8d","d7bb8f"][beach_rng.randi_range(0,4)])
			var axes := Basis(Vector3.UP,beach_rng.randf_range(-.22,.98))
			var o := target("prop",at+Vector3.UP*1.31,Vector3(3.3,2.65,3.3),false)
			o.cost=20
			b.put(o.part,"wheel",at+Vector3.UP*1.36,Vector3(.073,2.73,.073),WHITE)
			b.put(o.part,"cone",at+Vector3.UP*2.26,Vector3(3.54,.78,3.54),shade,axes)
			for side: int in [-1,1]:
				var chair := at+axes.z*.74*side
				b.put(o.part,"solid",chair+Vector3.UP*.29,Vector3(1.44,.092,.718),WHITE,axes)
				b.put(o.part,"solid",chair+Vector3.UP*.352,Vector3(1.37,.071,.647),shade,axes)
				var recline := axes*Basis(Vector3.BACK,-.74)
				b.put(o.part,"solid",chair-axes.x*.927+Vector3.UP*.573,Vector3(.74,.09,.718),WHITE,recline)
				b.put(o.part,"solid",chair-axes.x*.885+Vector3.UP*.609,Vector3(.71,.061,.647),shade,recline)
				for leg in [-1,1]:
					b.put(o.part,"solid",chair+axes.x*.524*leg+Vector3.UP*.142,Vector3(.066,.294,.635),WHITE,axes)
	for i in 16:
		var path := Curve3D.new()
		path.add_point(Vector3(-1330,Coast.SEA,760+i*39))
		path.add_point(Vector3(-800,Coast.SEA,490+i*42))
		path.add_point(Vector3(125,Coast.SEA,250+i*57))
		path.add_point(Vector3(1390,Coast.SEA,505+i*62))
		_car(path,rng.randf(),1 if i%2 else -1,0.,false,true)

func nearest_road(p: Vector3) -> String:
	var name_of_road := ""
	var closest := 78.*78.
	var cell := Vector2i(floori(p.x/80),floori(p.z/80))
	for x in range(-1,2):
		for y in range(-1,2):
			for r in road_names.get(cell+Vector2i(x,y),[]):
				var d := Vector2(p.x,p.z).distance_squared_to(r[0])
				if d<closest:
					closest=d
					name_of_road=r[1]
	return name_of_road

func nearby(point: Vector3,radius: float) -> Array[Target]:
	var selection: Array[Target]=[]
	var extent := radius+max_extent
	for x in range(floori((point.x-extent)/155.),floori((point.x+extent)/155.)+1):
		for z in range(floori((point.z-extent)/155.),floori((point.z+extent)/155.)+1):
			var tile := Vector2i(x,z)
			if lots.has(tile):selection.append_array(lots[tile])
	for i in range(static_count,targets.size()):selection.append(targets[i])
	return selection

func alarm(at: Vector3, radius: float) -> void:
	for car in traffic:
		if not car.live:continue
		var distance := at.distance_to(car.position)
		if distance<radius:car.panic=maxf(car.panic,5.*(1.-distance/radius))

func _yield_traffic(dt: float, vehicles: Array) -> void:
	# Cars sharing a lane with the convoy keep their order. Cars ahead
	# clear the approach, cars behind queue at the stopped vehicles.
	for v in vehicles:
		var unit: Target=v.target
		if not unit.visible or not unit.route:continue
		var dir := signf(unit.speed)
		var ahead: Array[Target]=[]
		var behind: Array[Target]=[]
		for car in traffic:
			if not car.live or car.route!=unit.route or dir*car.speed<0. or absf(car.lane-unit.lane)>3.1:continue
			if (car.progress-unit.progress)*dir>0.:ahead.append(car)
			else:behind.append(car)
		for queue: Array[Target] in [ahead,behind]:
			var order := dir if queue==ahead else -dir
			queue.sort_custom(func(a,b):return order*a.progress<order*b.progress)
			var prev := unit
			for car in queue:
				var gap := order*(car.progress-prev.progress)
				var limit := (car.size.x+prev.size.x)*.5+1.14
				if gap<limit:
					car.progress=wrapf(prev.progress+limit*order,0.,car.route.get_baked_length())
				elif prev==unit and order==dir and gap<limit+8. and v.state==v.State.DRIVING:
					car.progress=wrapf(car.progress+dir*dt*maxf(0.,v.drive_speed-absf(car.speed)+1.5),0.,car.route.get_baked_length())
				_position(car)
				car.part.move(car.transform)
				prev=car

func drive(dt: float, vehicles: Array) -> Array[Target]:
	var falling: Array[Target]=[]
	for o in traffic:
		if not o.live:continue
		o.panic=maxf(0.,o.panic-dt)
		o.progress=wrapf(o.progress+dt*o.speed*(1.+smoothstep(0.,2.6,o.panic)*.87),0.,o.route.get_baked_length())
		_position(o)
		o.part.move(o.transform)
		if o.on_bridge and not decks[clampi(int(o.progress/25.),0,decks.size()-1)].live:falling.append(o)
	_yield_traffic(dt,vehicles)
	return falling

func reset() -> void:
	response.clear()
	army.clear()
	blocks.restore()
	illumination.last=Vector3.INF
	for i in range(static_count,targets.size()):
		targets[i].restore()
