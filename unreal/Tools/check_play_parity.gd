extends SceneTree

# Drive the original simulation and normal input handler in an isolated practice
# space. Neither the player settings nor the Godot verification scene is modified.
const Sim = preload("res://game/simulation.gd")
const App = preload("res://main.gd")
const DT := 1. / 60.
const BASE := Vector3(0,300,0)
var sim := Sim.new()
var app := App.new()
var wall := StaticBody3D.new()
var cover := StaticBody3D.new()
var vehicle: Sim.Target
var captures := ""

func snapshot(name: String) -> void:
    if captures.is_empty():return
    app.ui.queue_redraw()
    await RenderingServer.frame_post_draw
    var frame:=root.get_texture().get_image()
    if not frame or frame.save_png(captures.path_join(name+".png"))!=OK:
        push_error("Could not capture "+name)
        quit(1)

func _initialize() -> void:
    run.call_deferred()

func box(body: StaticBody3D, at: Vector3, size: Vector3) -> void:
    var shape := CollisionShape3D.new()
    var geometry := BoxShape3D.new()
    geometry.size=size
    shape.shape=geometry
    body.position=at
    body.collision_layer=1
    body.add_child(shape)
    root.add_child(body)

func advance(count: int) -> void:
    for i in count:
        await physics_frame
        sim.tick(DT)

func tap(code: Key) -> void:
    var event := InputEventKey.new()
    event.physical_keycode=code
    event.pressed=true
    app.handle_event(event)

func record(scenario: String, value: int) -> void:
    print("BUSAN_PLAY ",scenario,"=",value)

func place() -> void:
    sim.reaction.reset(sim)
    sim.impacts.reset()
    sim.dispatch.hp=100
    sim.dispatch.last_hit=0
    sim.dispatch.hit_from=""
    sim.body.position=BASE
    sim.body.velocity=Vector3.ZERO
    sim.flying=true
    sim.swimming=false
    sim.test_dir=Vector3.ZERO
    sim.yaw=0.
    sim.pitch=0.
    sim.clear_input()
    sim.cooldown.fill(0.)
    cover.position=BASE+Vector3.LEFT*60.
    wall.position=cover.position

func road_case(key: String, model: int, speed: float, pilot: float, lateral := 0.) -> void:
    place()
    var length := [4.33,8.4,10.][model] as float
    vehicle.size=Vector3(length,[1.62,2.9,2.54][model],3.5 if model==2 else 2.)
    vehicle.kind="boat" if model==2 else "car"
    vehicle.speed=speed
    vehicle.progress=90.-length*.5-3.2
    vehicle.lane=lateral
    sim.city._position(vehicle)
    sim.test_dir=Vector3.FORWARD*pilot/50.
    sim.body.velocity=Vector3.FORWARD*pilot
    var knocked := false
    var direction := 0
    for i in 42:
        var before := sim.dispatch.hp
        await advance(1)
        if sim.dispatch.hp<before:
            knocked=sim.reaction.active()
            var v := sim.reaction.momentum if knocked else sim.body.velocity
            direction=signi(roundi(v.dot(Vector3.FORWARD)*100.))
    record(key,100-sim.dispatch.hp)
    record(key+"_push",direction)
    record(key+"_down",int(knocked))

func power_case(key: String, skill: int, distance: float, delayed: int=0) -> void:
    place()
    vehicle.progress=5.
    sim.city._position(vehicle)
    wall.position=BASE+Vector3.FORWARD*(distance+.25)+Vector3.UP*2.
    await advance(4)
    if skill!=3:tap([KEY_1,KEY_2,KEY_3][skill])
    tap(KEY_E if skill==3 else KEY_Z)
    await advance(1)
    if delayed==1:sim.body.position+=Vector3.RIGHT*80.
    if delayed==2:cover.position=BASE+Vector3.FORWARD*(distance*.5)+Vector3.UP*2.
    await advance(76 if skill==2 else 12)
    record(key,100-sim.dispatch.hp)

func neighbourhood() -> void:
    place()
    app.settings.quality=1
    sim.body.position=Vector3(-1760.,.02,503.)
    var c:=sim.pedestrians
    c.entries=0
    c.exits=0
    await advance(5)
    record("crowd_capacity",int(c.walkers.size()>20 and c.walkers.size()<=184))
    record("door_count",c.paths.entrance_count)
    record("shop_signs",sim.city.find_children("*","Label3D",true,false).filter(func(label):return label.get_parent() is Sim.Target).size())
    # Only street time is accelerated, through the same step the game calls each physics frame.
    for i in 1500:
        c.step(DT,sim.body.position,1)
        if i==179:await snapshot("godot-sidewalk")
    record("door_arrival",int(c.entries>0))
    record("door_departure",int(c.exits>0))
    var where: Vector3=c.stations[1].center
    var offset:=Vector3(-.8,.08,1.6)
    sim.body.position=where+offset
    sim.yaw=atan2(offset.x,offset.z)
    sim.pitch=-.157
    sim.flying=true
    await advance(10)
    tap(KEY_G)
    record("resident_chat",int(sim.talk.active and sim.talk.partner==c.resident(1)))
    await snapshot("godot-resident-chat")
    tap(KEY_1)
    record("local_story",int(sim.talk.active and sim.talk.stage==1))
    tap(KEY_G)
    await advance(2)
    tap(KEY_G)
    tap(KEY_2)
    record("quest_hint",int(sim.talk.active and sim.talk.stage==2))
    tap(KEY_G)
    c.resident(1).panic=3.
    await advance(1)
    tap(KEY_G)
    record("panic_blocks_talk",int(sim.talk.partner!=c.resident(1)))
    c.reset()
    c.step(DT,where,1)
    var resident:=c.resident(1)
    record("resident_restored",int(resident.hp==100 and resident.panic==0. and not resident.door))
    for air: bool in [false,true]:
        sim.flying=air
        sim.travel_pending=Vector2.ZERO
        sim._travel()
        record("travel_air_cm" if air else "travel_ground_cm",roundi(sim.body.position.y*100.))
        record("travel_air_pitch" if air else "travel_ground_pitch",roundi(sim.pitch*1000.))

func run() -> void:
    var audio := app.audio
    root.add_child(audio)
    audio.setup(true)
    root.add_child(sim)
    app.settings.quests=PackedInt32Array([16,16,16,16])
    app.settings.quality=0
    sim.setup(audio,app.settings,true)
    app.sim=sim
    app.testing=true
    app.ui.screen="game"
    var args:=OS.get_cmdline_user_args()
    if not args.is_empty() and DisplayServer.get_name()!="headless":
        captures=args[0]
        DirAccess.make_dir_recursive_absolute(captures)
        var layer:=CanvasLayer.new()
        root.add_child(layer)
        layer.add_child(app.ui)
        app.ui.setup(app)
        app.ui.sim=sim
    box(StaticBody3D.new(),BASE-Vector3.UP*.5,Vector3(120,1,220))
    box(wall,BASE+Vector3.LEFT*60.,Vector3(8,8,.5))
    box(cover,BASE+Vector3.LEFT*60.,Vector3(8,8,.5))
    vehicle=sim.city.target("car",Vector3.ZERO,Vector3(4.33,1.62,2.),false)
    vehicle.on_bridge=true
    vehicle.route=Curve3D.new()
    vehicle.route.add_point(BASE+Vector3.BACK*90.)
    vehicle.route.add_point(BASE+Vector3.FORWARD*90.)
    await road_case("car_slow",0,8.,0.)
    await road_case("car_light",0,12.,0.)
    await road_case("car_normal",0,18.,0.)
    await road_case("bus_normal",1,18.,0.)
    await road_case("boat_relative",2,7.,-6.)
    await road_case("matched_speed",0,18.,18.)
    await road_case("opposing",0,12.,-6.)
    await road_case("beside",0,18.,0.,3.8)
    await power_case("beam_near",1,1.5)
    await power_case("shell_half",0,8.25)
    await power_case("meteor_half",2,28.5)
    await power_case("meteor_escape",2,28.5,1)
    await power_case("meteor_cover",2,28.5,2)
    await power_case("wave",3,20.)
    await neighbourhood()
    print("BUSAN_PLAY done")
    app.ui.free()
    app.free()
    quit()
