extends SceneTree

const CityTarget = preload("res://game/target.gd")

# Rebuild the portable source art from the meshes used by the shipped Godot game.
var models := {}

class SourceBatches extends "res://game/batches.gd":
    var snapshot := {}

    func finish() -> void:
        # The headless rendering server does not retain GPU instance buffers.
        for key: String in lists:
            var dl: DrawList=lists[key]
            snapshot[key]=[dl.transforms.duplicate(),dl.colors.duplicate()]
        super.finish()

func _initialize() -> void:
    export_models.call_deferred()

func append_mesh(key: String, mesh: Mesh, frame := Transform3D.IDENTITY, tint := Color.WHITE, glow := -1.) -> void:
    if not models.has(key): models[key] = {"v": [], "i": []}
    var model: Dictionary = models[key]
    for surface in mesh.get_surface_count():
        var a := mesh.surface_get_arrays(surface)
        var start: int = model.v.size()
        for i in a[Mesh.ARRAY_VERTEX].size():
            var p: Vector3 = frame * a[Mesh.ARRAY_VERTEX][i]
            var n: Vector3 = (frame.basis.inverse().transposed()*a[Mesh.ARRAY_NORMAL][i]).normalized()
            var uv: Vector2 = a[Mesh.ARRAY_TEX_UV][i] if a[Mesh.ARRAY_TEX_UV] != null else Vector2.ZERO
            var c: Color = a[Mesh.ARRAY_COLOR][i] if a[Mesh.ARRAY_COLOR] != null else Color.WHITE
            c *= tint
            if glow >= 0.: uv = Vector2(glow,0)
            model.v.append([p.x,p.y,p.z,n.x,n.y,n.z,uv.x,uv.y,c.r,c.g,c.b,c.a])
        if a[Mesh.ARRAY_INDEX] == null or a[Mesh.ARRAY_INDEX].is_empty():
            for i in a[Mesh.ARRAY_VERTEX].size(): model.i.append(start+i)
        else:
            for i: int in a[Mesh.ARRAY_INDEX]: model.i.append(start+i)

func export_models() -> void:
    var args := OS.get_cmdline_user_args()
    if args.size() != 1:
        push_error("Pass the SourceArt/models.json.z output path after --")
        quit(1)
        return
    for i in 6:
        append_mesh("Walker%d"%i,preload("res://game/pedestrian_mesh.gd").new().create(i))
    append_mesh("DistantPerson",preload("res://game/pedestrian_mesh.gd").new().distant())
    var crowd := preload("res://game/crowd_render.gd").new()
    append_mesh("DoorFrame",crowd.door_mesh(true))
    append_mesh("DoorPanel",crowd.door_mesh(false))
    crowd.free()
    for key: String in ["Film","BuoyOff","BuoyOn","GateNext","GateLater","StarDay","StarNight","CoreDay","CoreNight"]:
        var prop := preload("res://game/quest_prop.gd").new()
        root.add_child(prop)
        if key=="Film": prop.film()
        elif key.begins_with("Buoy"): prop.buoy(0,key=="BuoyOn")
        elif key.begins_with("Gate"): prop.gate(14.,Vector3.UP,key=="GateNext")
        else: prop.meteor(key.begins_with("Core"),key.ends_with("Night"))
        for part: MeshInstance3D in prop.find_children("*","MeshInstance3D",true,false):
            var mat: StandardMaterial3D=part.material_override
            append_mesh(key,part.mesh,part.global_transform,mat.albedo_color.srgb_to_linear(),mat.emission_energy_multiplier if mat.emission_enabled else 0.)
        prop.free()
    append_mesh("Car",preload("res://game/vehicles.gd").new().create(false))
    append_mesh("Bus",preload("res://game/vehicles.gd").new().create(true))
    var pilot := preload("res://game/pilot.gd").new()
    root.add_child(pilot)
    pilot.setup()
    pilot.stand()
    for node: Node in pilot.find_children("*","MeshInstance3D",true,false):
        if not pilot.jets.has(node): append_mesh("Pilot",node.mesh,node.global_transform)
    var gloves := preload("res://game/gauntlets.gd").new()
    root.add_child(gloves)
    gloves.setup()
    var joints := {"SuitChest":pilot.torso,"SuitHead":pilot.head}
    for i in 2:
        var side := "L" if i==0 else "R"
        for pair in [["Shoulder",pilot.arms],["Forearm",pilot.elbows],["Thigh",pilot.legs],
                     ["Shin",pilot.knees],["Boot",pilot.feet],["Glove",gloves.arms]]:
            joints["Suit"+pair[0]+side]=pair[1][i]
    for key: String in joints:
        for child: Node in joints[key].get_children():
            if child is MeshInstance3D and not pilot.jets.has(child):
                append_mesh(key,child.mesh,child.transform)
    append_mesh("SuitJet",pilot.jets[0].mesh)
    var coast := preload("res://game/coast.gd").new()
    root.add_child(coast)
    coast.setup()
    var city := preload("res://game/city.gd").new()
    city.b.free()
    var batches:=SourceBatches.new()
    city.b=batches
    root.add_child(city)
    city.create(coast)
    var skip := {}
    for owner in city.bridge + city.traffic + [city.response.craft,city.army.craft]:
        for j in owner.part.indices.size():
            var id: int=owner.part.batches[j].get_instance_id()
            if not skip.has(id): skip[id]={}
            skip[id][owner.part.indices[j]]=true
    var scenery := []
    for key: String in city.b.lists:
        var dl=city.b.lists[key]
        if key in ["bus","sedan"]: continue
        var shape := "Tree" if key.begins_with("foliage_") else "Parasol" if key=="cone" else "Cylinder" if key=="wheel" else "Box"
        if not models.has(shape): append_mesh(shape,dl.mm.mesh)
        var omitted: Dictionary=skip.get(dl.mm.get_instance_id(),{})
        var transforms: Array=batches.snapshot[key][0]
        var colors: PackedColorArray=batches.snapshot[key][1]
        for i in transforms.size():
            if omitted.has(i): continue
            var transform: Transform3D=transforms[i]
            var color: Color=colors[i]
            if transform.origin.length_squared()<.25 or absf(transform.basis.determinant())<.0000001: continue
            var right:=transform.basis.x
            var up:=transform.basis.y
            var back:=transform.basis.z
            var p:=transform.origin
            scenery.append([shape,p.x,p.y,p.z,right.x,right.y,right.z,up.x,up.y,up.z,back.x,back.y,back.z,color.r,color.g,color.b])
    if scenery.size()<1000:
        push_error("Scene export could not read the original instance transforms")
        quit(1)
        return
    var routes := []
    var vehicles := []
    var curve_ids := {}
    for unit in city.traffic:
        var curve: Curve3D=unit.route
        var id:=curve.get_instance_id()
        if not curve_ids.has(id):
            curve_ids[id]=routes.size()
            var points := []
            for j in curve.point_count:
                var p:=curve.get_point_position(j)
                points.append([p.x,p.y,p.z])
            routes.append(points)
        var model: String="Boat" if unit.kind=="boat" else "Bus" if unit.part.batches.has(city.b.lists["bus"].mm) else "Car"
        vehicles.append([model,curve_ids[id],unit.progress,unit.speed,unit.lane,unit.on_bridge,unit.tint.r,unit.tint.g,unit.tint.b])
        if model=="Boat" and not models.has(model):
            for j in unit.part.batches.size():
                append_mesh(model,unit.part.batches[j].mesh,unit.part.originals[j])
    var audio:=preload("res://game/sound.gd").new()
    root.add_child(audio)
    audio.setup(true)
    var sounds:={}
    for key: String in audio.samples:
        sounds[key]=Marshalls.raw_to_base64(audio.samples[key].data)
    var signs: Array=[]
    var texts: Dictionary={}
    for label: Label3D in city.find_children("*","Label3D",true,false):
        var word:=label.text
        var owner=label.get_parent()
        if not owner is CityTarget:continue
        if not texts.has(word):
            var tag:="ShopSign%02d"%texts.size()
            var letters:=QuadMesh.new()
            letters.size=label.font.get_string_size(word,HORIZONTAL_ALIGNMENT_LEFT,-1,label.font_size)*.01
            append_mesh(tag,letters,Transform3D.IDENTITY,label.modulate.srgb_to_linear())
            texts[word]=tag
        var p:=label.global_position
        var n:=label.global_basis.z
        signs.append([texts[word],owner.map_id,p.x,p.y,p.z,n.x,n.z,label.pixel_size/.01,word])
    var fixtures: Array=[]
    for group: Array in city.illumination.cells.values():
        for row: Array in group:
            var p: Vector3=row[1]
            fixtures.append([row[0].map_id,p.x,p.y,p.z,row[2],row[0].base_y])
    var data:=JSON.stringify({"models":models,"scenery":scenery,"routes":routes,"vehicles":vehicles,"sounds":sounds,"signs":signs,"fixtures":fixtures},"",false,false).to_utf8_buffer()
    var file:=FileAccess.open(args[0],FileAccess.WRITE)
    if not file:
        push_error("Could not open art output")
        quit(1)
        return
    file.store_buffer(data.compress(FileAccess.COMPRESSION_DEFLATE))
    file.close()
    print("UE source art: ",models.size()," models, ",scenery.size()," scene instances")
    quit()
