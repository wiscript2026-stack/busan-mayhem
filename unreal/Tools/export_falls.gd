extends SceneTree

# Sample the original civilian solver in a flat practice space. Coefficients
# span [-32,32] and use two texels so the position data survives PNG import.
const Rig=preload("res://game/fall_rig.gd")
const Terrain=preload("res://game/terrain.gd")
const Person=preload("res://game/pedestrians.gd")

func _initialize() -> void:
    bake.call_deferred()

func bake() -> void:
    var args:=OS.get_cmdline_user_args()
    if args.size()!=1:
        quit(1)
        return
    Terrain.grid.resize(Terrain.NX*Terrain.NZ)
    Terrain.grid.fill(0.)
    var stage:=Node3D.new()
    root.add_child(stage)
    await physics_frame
    var space:=stage.get_world_3d().direct_space_state
    var atlas:=Image.create_empty(128,2048,false,Image.FORMAT_RGBA8)
    var sample:=Image.create_empty(36,1,false,Image.FORMAT_RGBAF)
    var walker:=Person.Walker.new()
    for clip in 16:
        var rig:=Rig.new()
        walker.phase=.7 if clip<8 else 2.2
        walker.stride=1. if clip<8 else 2.
        var direction:=Vector3.FORWARD.rotated(Vector3.UP,-(clip%8)*TAU/8.)
        rig.start(walker,space,direction,4.5 if clip<8 else 8.)
        for frame in 72:
            if frame<=41:rig.advance(1./24.)
            else:rig.recover(float(frame-42)/29.,0.,Vector3.ZERO)
            rig.write_pose(sample,0)
            for x in 36:
                var value:=sample.get_pixel(x,0)
                var hi:=Color(0,0,0,0)
                var lo:=Color(0,0,0,0)
                for j in 4:
                    var q:=roundi((value[j]+32.)*65535./64.)
                    assert(q>=0 and q<=65535)
                    hi[j]=float(q>>8)/255.
                    lo[j]=float(q&255)/255.
                atlas.set_pixel(2*x,clip*72+frame,hi)
                atlas.set_pixel(2*x+1,clip*72+frame,lo)
    var err:=atlas.save_png(args[0])
    walker.collider.free()
    walker.free()
    print("Busan civilian poses ",16*72," samples x 12 joints")
    quit(0 if err==OK else 1)
