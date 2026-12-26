"""Import the prepared actual mesh and its authored materials into the isolated sample folder."""
from pathlib import Path
import unreal as u

WORK = Path(u.Paths.convert_relative_path_to_full(u.Paths.project_intermediate_dir())) / "CitizenSample"
DEST = "/Game/CitizenSample"
lib = u.EditorAssetLibrary
tools = u.AssetToolsHelpers.get_asset_tools()
edit = u.MaterialEditingLibrary


def imported(filename, expected_class):
    source = WORK / filename
    subdir = f"{source.stem}/StaticMeshes/" if expected_class == u.StaticMesh else ""
    cached = f"{DEST}/{subdir}{source.stem}"
    local = WORK.parents[1] / "Content" / (cached.removeprefix("/Game/") + ".uasset")
    if local.is_file() and local.stat().st_mtime >= source.stat().st_mtime and lib.does_asset_exist(cached):
        existing = lib.load_asset(cached)
        if isinstance(existing, expected_class):
            return existing
    task = u.AssetImportTask()
    task.filename = str(source)
    task.destination_path = DEST
    task.automated = True
    task.replace_existing = True
    task.save = True
    tools.import_asset_tasks([task])
    for path in task.imported_object_paths:
        if str(path).rsplit(".", 1)[-1] == source.stem:
            asset = lib.load_asset(path)
            if isinstance(asset, expected_class):
                return asset
    raise RuntimeError(f"Import failed for {filename}: {list(task.imported_object_paths)}")


def texture(filename, compression, srgb, group):
    asset = imported(filename, u.Texture2D)
    asset.set_editor_property("compression_settings", compression)
    asset.set_editor_property("srgb", srgb)
    asset.set_editor_property("lod_group", group)
    if srgb:
        asset.set_editor_property("max_texture_size", 8192)
    lib.save_loaded_asset(asset)
    return asset


def local_material(name, model):
    name = "M_Photographer" + name
    path = f"{DEST}/{name}"
    mat = lib.load_asset(path) if lib.does_asset_exist(path) else tools.create_asset(name,DEST,u.Material,u.MaterialFactoryNew())
    edit.delete_all_material_expressions(mat)
    mat.set_editor_property("shading_model",model)
    return mat


def sample(mat, tex, sampler, y):
    node = edit.create_material_expression(mat,u.MaterialExpressionTextureSample,-760,y)
    node.texture = tex
    node.sampler_type = sampler
    return node


def output(mat, prop, code, sources, kind, y):
    node = edit.create_material_expression(mat,u.MaterialExpressionCustom,-350,y)
    pins = []
    for name, _, _ in sources:
        pin = u.CustomInput()
        pin.set_editor_property("input_name",name)
        pins.append(pin)
    node.set_editor_property("inputs",pins)
    node.set_editor_property("output_type",kind)
    node.set_editor_property("code",code)
    for (name,src,channel) in sources:
        if not edit.connect_material_expressions(src,channel,node,name):
            raise RuntimeError(f"Missing {name} for {mat.get_name()}")
    if not edit.connect_material_property(node,"",prop):
        raise RuntimeError(f"Missing {prop} for {mat.get_name()}")


def finish(mat):
    edit.recompile_material(mat)
    lib.save_loaded_asset(mat,False)
    return mat


def melton_material(nap):
    mat = local_material("MeltonWool",u.MaterialShadingModel.MSM_CLOTH)
    mat.set_editor_property("two_sided",True)
    mp = u.MaterialProperty
    vec,scalar = u.CustomMaterialOutputType.CMOT_FLOAT3,u.CustomMaterialOutputType.CMOT_FLOAT1
    swatch = sample(mat,nap,u.MaterialSamplerType.SAMPLERTYPE_LINEAR_COLOR,0)
    inputs = [("Nap",swatch,"RGB")]
    channels = []
    for channel,name in enumerate(("UV","Pattern","Finish")):
        node = edit.create_material_expression(mat,u.MaterialExpressionTextureCoordinate,-760,210+channel*95)
        node.coordinate_index = channel
        channels.append((name,node,""))
    output(mat,mp.MP_BASE_COLOR,
           "float d=Pattern.x,w=Finish.y; float a=max(.015,fwidth(d)*.45); "
           "float trough=exp(-pow((d+.12)/(.15+a),2)); float lip=exp(-pow((d-.075)/(.11+a),2)); "
           "float thread=(1-smoothstep(.025,.056+a,abs(d-.32)))*"
           "(1-smoothstep(.14,.27+min(.2,fwidth(Pattern.y)),abs(frac(Pattern.y/.55)-.5))); "
           "float fold=1+w*(-.21*trough+.07*lip+.12*thread); "
           "return float3(.294,.260,.216)*(.84+.32*Nap.r)*lerp(1,1.075,Finish.x)*fold;",
           inputs+channels[1:],vec,-260)
    output(mat,mp.MP_NORMAL,
           "float d=Pattern.x; float2 u=ddx(UV),v=ddy(UV); float det=u.x*v.y-u.y*v.x; "
           "float2 grad=float2(ddx(d)*v.y-ddy(d)*u.y,ddy(d)*u.x-ddx(d)*v.x); "
           "grad=abs(det)>1e-10?grad/(det*6.4):float2(0,0); grad/=max(1,length(grad)); "
           "float q=d-.06, p=d+.14; float slope=-5.5*q*exp(-q*q/.029)+7.1*p*exp(-p*p/.026); "
           "return normalize(float3((Nap.gb-.5)*.82-.63*Finish.y*grad*slope,1));",
           inputs+channels,vec,-125)
    output(mat,mp.MP_ROUGHNESS,"return .845-.08*Nap.r;",inputs,scalar,0)
    output(mat,mp.MP_SPECULAR,"return .255;",inputs,scalar,115)
    output(mat,mp.MP_SUBSURFACE_COLOR,"return float3(.265,.237,.203)*(.91+.15*Nap.r);",inputs,vec,230)
    output(mat,mp.MP_CUSTOM_DATA0,"return .17+.08*Nap.r;",inputs,scalar,350)
    return finish(mat)


def skin_material(color, normal, surface, repaired):
    mat = local_material("RestoredSkin",u.MaterialShadingModel.MSM_SUBSURFACE_PROFILE)
    mp = u.MaterialProperty
    s = u.MaterialSamplerType
    vec,scalar = u.CustomMaterialOutputType.CMOT_FLOAT3,u.CustomMaterialOutputType.CMOT_FLOAT1
    pigment = sample(mat,color,s.SAMPLERTYPE_COLOR,-250)
    detail = sample(mat,normal,s.SAMPLERTYPE_NORMAL,0)
    response = sample(mat,surface,s.SAMPLERTYPE_MASKS,250)
    donor = sample(mat,repaired,s.SAMPLERTYPE_COLOR,500)
    mask = ("Weight",donor,"A")
    output(mat,mp.MP_BASE_COLOR,"return lerp(Original,LocalSkin,Weight);",
           [("Original",pigment,"RGB"),("LocalSkin",donor,"RGB"),mask],vec,-220)
    output(mat,mp.MP_NORMAL,"float strength=1-.965*saturate(Weight*1.52); "
           "return normalize(float3(Detail.xy*strength,lerp(1,Detail.z,strength)));",
           [("Detail",detail,"RGB"),mask],vec,-70)
    for y,(property_name,channel,target) in enumerate(((mp.MP_ROUGHNESS,"G",.53),(mp.MP_SPECULAR,"R",.34),
                                                      (mp.MP_OPACITY,"B",.89))):
        output(mat,property_name,f"return lerp(Original,{target},Weight);",
               [("Original",response,channel),mask],scalar,90+y*110)
    return finish(mat)


def hand_material(pigment,detail):
    mat = local_material("PhotographerHand",u.MaterialShadingModel.MSM_SUBSURFACE_PROFILE)
    mp = u.MaterialProperty
    vec,scalar = u.CustomMaterialOutputType.CMOT_FLOAT3,u.CustomMaterialOutputType.CMOT_FLOAT1
    skin = sample(mat,pigment,u.MaterialSamplerType.SAMPLERTYPE_COLOR,-180)
    finish_map=sample(mat,detail,u.MaterialSamplerType.SAMPLERTYPE_MASKS,140)
    output(mat,mp.MP_BASE_COLOR,"return Color*float3(.94,.855,.825)*(1-.105*Fold);",
           [("Color",skin,"RGB"),("Fold",finish_map,"A")],vec,-180)
    output(mat,mp.MP_NORMAL,"float2 xy=SampleData.rg*2-1; return normalize(float3(xy,sqrt(saturate(1-dot(xy,xy)))));",
           [("SampleData",finish_map,"RGB")],vec,30)
    edit.connect_material_property(finish_map,"B",mp.MP_ROUGHNESS)
    for i,(prop,value) in enumerate(((mp.MP_SPECULAR,.32),(mp.MP_OPACITY,.89))):
        node=edit.create_material_expression(mat,u.MaterialExpressionConstant,-350,i*100)
        node.r=value
        edit.connect_material_property(node,"",prop)
    return finish(mat)


def undersleeve_material():
    mat = local_material("InnerCuff",u.MaterialShadingModel.MSM_CLOTH)
    mp = u.MaterialProperty
    vec,scalar = u.CustomMaterialOutputType.CMOT_FLOAT3,u.CustomMaterialOutputType.CMOT_FLOAT1
    uv = edit.create_material_expression(mat,u.MaterialExpressionTextureCoordinate,-700,0)
    data = [("UV",uv,"")]
    # Approximately 72 ribs around one wrist. Derivative filtering keeps the
    # close knitted loops legible without a high-contrast stripe at a distance.
    pattern = ("float2 p=6.2831853*UV; float fade=1-smoothstep(.16,.61,fwidth(UV.x)); "
               "float rib=cos(p.x+.15*sin(p.y)); float loop=sin(2*p.y+.85*cos(p.x)); ")
    output(mat,mp.MP_BASE_COLOR,pattern+"return float3(.129,.181,.210)*(1+fade*(.132*rib+.027*loop));",data,vec,-220)
    output(mat,mp.MP_NORMAL,pattern+"return normalize(float3(fade*.36*sin(p.x+.15*sin(p.y)),fade*.10*loop,1));",data,vec,-100)
    output(mat,mp.MP_ROUGHNESS,"return .82;",data,scalar,20)
    output(mat,mp.MP_SPECULAR,"return .25;",data,scalar,120)
    output(mat,mp.MP_SUBSURFACE_COLOR,"return float3(.14,.19,.217);",data,vec,220)
    output(mat,mp.MP_CUSTOM_DATA0,"return .23;",data,scalar,320)
    return finish(mat)


def neckline_material(fibers):
    mat=local_material("NeckHair",u.MaterialShadingModel.MSM_HAIR)
    mat.set_editor_property("blend_mode",u.BlendMode.BLEND_MASKED)
    mat.set_editor_property("two_sided",True)
    mat.set_editor_property("opacity_mask_clip_value",.43)
    mat.set_editor_property("tangent_space_normal",True)
    mp=u.MaterialProperty
    vec,scalar=u.CustomMaterialOutputType.CMOT_FLOAT3,u.CustomMaterialOutputType.CMOT_FLOAT1
    tex=sample(mat,fibers,u.MaterialSamplerType.SAMPLERTYPE_LINEAR_COLOR,-100)
    uv=edit.create_material_expression(mat,u.MaterialExpressionTextureCoordinate,-740,150)
    edge=edit.create_material_expression(mat,u.MaterialExpressionTextureCoordinate,-740,280)
    edge.coordinate_index=1
    fiber=[("Fiber",tex,"RGB")]
    output(mat,mp.MP_BASE_COLOR,
           "return lerp(float3(.018,.010,.0068),float3(.112,.062,.039),saturate(Fiber.r));",
           fiber,vec,-320)
    output(mat,mp.MP_NORMAL,"return normalize(float3((Fiber.g-.5)*.54,1,.08));",fiber,vec,-185)
    output(mat,mp.MP_ROUGHNESS,"return .48+.12*Fiber.b;",fiber,scalar,-55)
    output(mat,mp.MP_SPECULAR,"return .23;",fiber,scalar,35)
    output(mat,mp.MP_METALLIC,"return .52;",fiber,scalar,135)
    output(mat,mp.MP_CUSTOM_DATA0,"return .64;",fiber,scalar,230)
    output(mat,mp.MP_OPACITY_MASK,
           "float tip=-.55+5.2*(Fiber.r-.5)+.61*sin(96*Flow.x+7*Flow.y); "
           "float aa=clamp(fwidth(Edge.x)*.55,.14,1.0); return smoothstep(-aa,aa,tip-Edge.x);",
           fiber+[("Flow",uv,""),("Edge",edge,"")],scalar,340)
    return finish(mat)


def trim_material(name, shade, roughness, slopes):
    asset_name = "M_Photographer" + name
    path = f"{DEST}/{asset_name}"
    mat = lib.load_asset(path) if lib.does_asset_exist(path) else tools.create_asset(asset_name, DEST, u.Material, u.MaterialFactoryNew())
    edit.delete_all_material_expressions(mat)
    color = edit.create_material_expression(mat, u.MaterialExpressionConstant3Vector, -350, -120)
    color.constant = u.LinearColor(*shade, 1)
    edit.connect_material_property(color, "", u.MaterialProperty.MP_BASE_COLOR)
    rough = edit.create_material_expression(mat, u.MaterialExpressionConstant, -350, 0)
    rough.r = roughness
    edit.connect_material_property(rough, "", u.MaterialProperty.MP_ROUGHNESS)
    uv = edit.create_material_expression(mat, u.MaterialExpressionTextureCoordinate, -650, 180)
    normal = edit.create_material_expression(mat, u.MaterialExpressionCustom, -350, 180)
    pin = u.CustomInput()
    pin.set_editor_property("input_name", "UV")
    normal.set_editor_property("inputs", [pin])
    normal.set_editor_property("output_type", u.CustomMaterialOutputType.CMOT_FLOAT3)
    normal.set_editor_property("code", "float2 p=6.2831853*UV; float fade=1-smoothstep(.14,.7,max(fwidth(UV.x),fwidth(UV.y))); "
                             + slopes + " return normalize(float3(s*fade,1));")
    edit.connect_material_expressions(uv, "", normal, "UV")
    edit.connect_material_property(normal, "", u.MaterialProperty.MP_NORMAL)
    edit.recompile_material(mat)
    lib.save_loaded_asset(mat, False)
    return mat


def hair_material(name, fibers):
    masked = name != "HairFoundation"
    loose = name == "LooseHair"
    asset_name = "M_Photographer" + name
    path = f"{DEST}/{asset_name}"
    mat = lib.load_asset(path) if lib.does_asset_exist(path) else tools.create_asset(
        asset_name, DEST, u.Material, u.MaterialFactoryNew())
    edit.delete_all_material_expressions(mat)
    mat.set_editor_property("shading_model", u.MaterialShadingModel.MSM_HAIR if loose
                            else u.MaterialShadingModel.MSM_DEFAULT_LIT)
    mat.set_editor_property("blend_mode", u.BlendMode.BLEND_MASKED if masked else u.BlendMode.BLEND_OPAQUE)
    mat.set_editor_property("two_sided", masked)
    mat.set_editor_property("opacity_mask_clip_value", .32)
    mat.set_editor_property("tangent_space_normal", True)
    mp = u.MaterialProperty
    tex = edit.create_material_expression(mat, u.MaterialExpressionTextureSample, -750, -120)
    tex.texture = fibers
    tex.sampler_type = u.MaterialSamplerType.SAMPLERTYPE_LINEAR_COLOR
    uv = edit.create_material_expression(mat, u.MaterialExpressionTextureCoordinate, -750, 130)

    def expression(code, kind, prop, top):
        node = edit.create_material_expression(mat, u.MaterialExpressionCustom, -380, top)
        pins = []
        for label in ("Fiber", "UV"):
            pin = u.CustomInput()
            pin.set_editor_property("input_name", label)
            pins.append(pin)
        node.set_editor_property("inputs", pins)
        node.set_editor_property("output_type", kind)
        node.set_editor_property("code", code)
        edit.connect_material_expressions(tex, "RGB", node, "Fiber")
        edit.connect_material_expressions(uv, "", node, "UV")
        if not edit.connect_material_property(node, "", prop):
            raise RuntimeError(f"Failed to connect {asset_name} to {prop}")

    vec = u.CustomMaterialOutputType.CMOT_FLOAT3
    scalar = u.CustomMaterialOutputType.CMOT_FLOAT1
    expression("float id=pow(saturate(Fiber.r),1.43); "
               "return lerp(float3(.013,.008,.0058),float3(.118,.066,.041),id)"
               "*(.83+.17*smoothstep(.10,.78,UV.y));", vec, mp.MP_BASE_COLOR, -300)
    # The opaque mass picks up diffuse sky fill on its actual surface normal;
    # loose fibres use UE's longitudinal hair reflection/transmission model.
    expression("return normalize(float3((Fiber.g-.5)*.63,1,.025+(.5-Fiber.b)*.33));",
               vec, mp.MP_NORMAL if loose else mp.MP_TANGENT, -90)
    expression("return .365+.215*Fiber.b;", scalar, mp.MP_ROUGHNESS, 110)
    expression("return .145+.205*Fiber.r;", scalar, mp.MP_SPECULAR, 210)
    if loose:
        constants = ((mp.MP_METALLIC, .40), (mp.MP_CUSTOM_DATA0, .42))
    else:
        expression("return normalize(float3((Fiber.g-.5)*.44+(Fiber.r-.5)*.16, "
                   "(Fiber.b-.5)*.08, 1));", vec, mp.MP_NORMAL, 10)
        constants = ((mp.MP_ANISOTROPY,.68),)
    for i, (prop, value) in enumerate(constants):
        node = edit.create_material_expression(mat, u.MaterialExpressionConstant, -380, 290+i*95)
        node.r = value
        edit.connect_material_property(node, "", prop)
    if masked:
        edit.connect_material_property(tex, "A", mp.MP_OPACITY_MASK)
    edit.recompile_material(mat)
    lib.save_loaded_asset(mat, False)
    return mat


def strand_material():
    name = "M_PhotographerStrands"
    path = f"{DEST}/{name}"
    mat = lib.load_asset(path) if lib.does_asset_exist(path) else tools.create_asset(
        name, DEST, u.Material, u.MaterialFactoryNew())
    edit.delete_all_material_expressions(mat)
    mat.set_editor_property("shading_model",u.MaterialShadingModel.MSM_HAIR)
    mat.set_editor_property("used_with_hair_strands",True)
    mat.set_editor_property("tangent_space_normal",False)
    attr = edit.create_material_expression(mat,u.MaterialExpressionHairAttributes,-350,-180)
    attr.set_editor_property("use_tangent_space",False)
    mp = u.MaterialProperty
    for channel, prop in (("BaseColor",mp.MP_BASE_COLOR),("Roughness",mp.MP_ROUGHNESS),("Tangent",mp.MP_NORMAL)):
        if not edit.connect_material_property(attr,channel,prop):
            raise RuntimeError(f"Missing groom attribute {channel}")
    for i,(prop,value) in enumerate(((mp.MP_SPECULAR,.235),(mp.MP_METALLIC,.205),(mp.MP_CUSTOM_DATA0,.30))):
        constant = edit.create_material_expression(mat,u.MaterialExpressionConstant,-350,180+80*i)
        constant.r = value
        edit.connect_material_property(constant,"",prop)
    edit.recompile_material(mat)
    lib.save_loaded_asset(mat,False)
    return mat


def run():
    mesh = imported("SM_ShorePhotographer.glb", u.StaticMesh)
    groups, compression = u.TextureGroup, u.TextureCompressionSettings
    color = texture("T_Photographer_Color.jpg", compression.TC_BC7, True, groups.TEXTUREGROUP_CHARACTER)
    normal = texture("T_Photographer_Normal.png", compression.TC_NORMALMAP, False, groups.TEXTUREGROUP_CHARACTER_NORMAL_MAP)
    surface = texture("T_Photographer_Surface.png", compression.TC_MASKS, False, groups.TEXTUREGROUP_CHARACTER_SPECULAR)
    fibers = texture("T_Photographer_Fibers.png", compression.TC_BC7, False, groups.TEXTUREGROUP_CHARACTER)
    nap = texture("T_Photographer_Melton.png", compression.TC_BC7, False, groups.TEXTUREGROUP_CHARACTER)
    repaired = texture("T_Photographer_SkinRepair.png", compression.TC_BC7, True, groups.TEXTUREGROUP_CHARACTER)
    hand_color = texture("T_Photographer_Hand.png", compression.TC_BC7, True, groups.TEXTUREGROUP_CHARACTER)
    hand_detail = texture("T_Photographer_HandDetail.png",compression.TC_MASKS,False,groups.TEXTUREGROUP_CHARACTER_SPECULAR)
    name = "M_ShorePhotographer"
    mat = lib.load_asset(f"{DEST}/{name}") if lib.does_asset_exist(f"{DEST}/{name}") else None
    if not mat:
        mat = tools.create_asset(name, DEST, u.Material, u.MaterialFactoryNew())
    edit.delete_all_material_expressions(mat)
    mat.set_editor_property("shading_model", u.MaterialShadingModel.MSM_SUBSURFACE_PROFILE)
    mp = u.MaterialProperty
    for y, tex, sampler, outputs in (
        (-200, color, u.MaterialSamplerType.SAMPLERTYPE_COLOR, [("RGB", mp.MP_BASE_COLOR)]),
        (70, normal, u.MaterialSamplerType.SAMPLERTYPE_NORMAL, [("RGB", mp.MP_NORMAL)]),
        (340, surface, u.MaterialSamplerType.SAMPLERTYPE_MASKS,
         [("R", mp.MP_SPECULAR), ("G", mp.MP_ROUGHNESS), ("B", mp.MP_OPACITY)])):
        node = edit.create_material_expression(mat, u.MaterialExpressionTextureSample, -350, y)
        node.texture = tex
        node.sampler_type = sampler
        for channel, pin in outputs:
            if not edit.connect_material_property(node, channel, pin):
                raise RuntimeError(f"Failed to connect {tex.get_name()} to {pin}")
    edit.recompile_material(mat)
    lib.save_loaded_asset(mat, False)
    slots = mesh.get_editor_property("static_materials")
    slot_ids = {str(slot.material_slot_name): i for i, slot in enumerate(slots)}
    mesh.set_material(slot_ids["ResidentSurface"], mat)
    mesh.set_material(slot_ids["MeltonWool"], melton_material(nap))
    mesh.set_material(slot_ids["RestoredSkin"], skin_material(color,normal,surface,repaired))
    mesh.set_material(slot_ids["PhotographerHand"],hand_material(hand_color,hand_detail))
    mesh.set_material(slot_ids["InnerCuff"], undersleeve_material())
    mesh.set_material(slot_ids["NeckHair"], neckline_material(fibers))
    mesh.set_material(slot_ids["Webbing"], trim_material("Webbing", (.021,.026,.029), .78,
                      "float2 s=.21*float2(sin(p.x*1.22+.7*cos(p.y*.62)), .53*sin(p.y*1.16+.9*sin(p.x)));"))
    mesh.set_material(slot_ids["Grip"],trim_material("Grip", (.017,.019,.020), .61,
                      "float2 s=.24*float2(sin(p.x+.8*sin(p.y))*cos(p.y*.81),sin(p.y*.81+.7*cos(p.x)));"))
    mesh.set_material(slot_ids["ShutterRemote"],trim_material("ShutterRemote",(.020,.022,.023),.69,
                      "float2 s=.032*float2(sin(2.6*p.x+.8*cos(p.y*1.4)),sin(2.1*p.y+.7*cos(2*p.x)));"))
    mesh.set_material(slot_ids["ShutterKeys"],trim_material("ShutterKeys",(.051,.054,.056),.52,
                      "float2 s=.018*float2(sin(p.x)*cos(p.y*.7),cos(p.x*.8)*sin(p.y));"))
    for slot in ("HairFoundation", "HairLocks", "LooseHair"):
        mesh.set_material(slot_ids[slot], hair_material(slot, fibers))
    triangles = list(u.BusanBakeCommandlet.build_study_lods(mesh))
    lib.save_loaded_asset(mesh, False)
    if len(triangles) != 3 or not (triangles[0] > 100000 and .32 < triangles[1] / triangles[0] < .40
                                   and .07 < triangles[2] / triangles[0] < .11):
        raise RuntimeError(f"Unexpected LOD results: {triangles}")
    count = u.BusanBakeCommandlet.build_study_hair(strand_material())
    if count != 40512:
        raise RuntimeError(f"Unexpected strand count: {count}")
    u.log(f"CITIZEN_SAMPLE authored groom strands={count}")
    for dusk in (False,True):
        if not u.BusanBakeCommandlet.build_study_sky(dusk):
            raise RuntimeError("Failed to build the coastal lighting probe")
    u.log(f"CITIZEN_SAMPLE imported {mesh.get_path_name()}, triangles={triangles}, bounds={mesh.get_bounding_box()}")


run()
