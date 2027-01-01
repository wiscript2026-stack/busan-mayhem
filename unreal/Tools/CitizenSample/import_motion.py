"""Import the bound citizen and bake the named motion templates as UE sequences."""
import json
from pathlib import Path

import unreal as u

LIB = u.EditorAssetLibrary
TOOLS = u.AssetToolsHelpers.get_asset_tools()
ROOT = "/Game/CitizenSample"
DEST = ROOT+"/Motion"
WORK = Path(u.Paths.convert_relative_path_to_full(u.Paths.project_intermediate_dir()))/"CitizenSample"


def save(asset):
    if not LIB.save_loaded_asset(asset, False):
        raise RuntimeError(f"Could not save {asset.get_path_name()}")


def phone_screen():
    path = DEST+"/M_PhoneDisplay"
    mat = LIB.load_asset(path) if LIB.does_asset_exist(path) else TOOLS.create_asset(
        "M_PhoneDisplay",DEST,u.Material,u.MaterialFactoryNew())
    edit = u.MaterialEditingLibrary
    edit.delete_all_material_expressions(mat)
    mat.set_editor_property("shading_model",u.MaterialShadingModel.MSM_UNLIT)
    view = edit.create_material_expression(mat,u.MaterialExpressionTextureSampleParameter2D,-820,-180)
    view.set_editor_property("parameter_name","LiveView")
    view.set_editor_property("texture",LIB.load_asset("/Engine/EngineResources/DefaultTexture"))
    uv = edit.create_material_expression(mat,u.MaterialExpressionTextureCoordinate,-820,50)
    inputs = [("Image",view,"RGB"),("UV",uv,"")]
    for i,name in enumerate(("Shutter","Recording","Brightness")):
        value = edit.create_material_expression(mat,u.MaterialExpressionScalarParameter,-820,180+140*i)
        value.set_editor_property("parameter_name",name)
        inputs.append((name,value,""))
    display = edit.create_material_expression(mat,u.MaterialExpressionCustom,-380,0)
    pins = []
    for name,_,_ in inputs:
        pin = u.CustomInput()
        pin.set_editor_property("input_name",name)
        pins.append(pin)
    display.set_editor_property("inputs",pins)
    display.set_editor_property("output_type",u.CustomMaterialOutputType.CMOT_FLOAT3)
    display.set_editor_property("code",
        "float d=length((UV-float2(.89,.50))*float2(2.15,1));"
        "float3 c=Image*(1-.72*smoothstep(.81,.82,UV.x));"
        "float3 key=lerp(float3(1,1,1),float3(1,.024,.015),Recording);"
        "c=lerp(c,key,1-smoothstep(.085,.098,d));"
        "c=lerp(c,float3(1,1,1),1-smoothstep(.005,.012,abs(d-.117)));"
        "float2 m=abs(UV-float2(.5,.5))*float2(2.15,1);"
        "float bracket=step(.085,min(m.x,m.y))*step(.16,max(m.x,m.y))*(1-smoothstep(.161,.17,max(m.x,m.y)));"
        "c=lerp(c,float3(1,1,1),bracket*.72);"
        "float rec=length((UV-float2(.5,.122))*float2(2.15,1));"
        "c=lerp(c,float3(.025,.015,.015),Recording*(1-smoothstep(.061,.07,rec)));"
        "c=lerp(c,float3(2,.028,.015),Recording*(1-smoothstep(.039,.049,rec)));"
        "return max(Brightness,.7)*lerp(c,float3(1,1,1),Shutter);")
    for name,node,pin in inputs:
        edit.connect_material_expressions(node,pin,display,name)
    edit.connect_material_property(display,"",u.MaterialProperty.MP_EMISSIVE_COLOR)
    edit.recompile_material(mat)
    save(mat)
    return mat


def import_mesh(name, kind):
    filename = WORK / (name+".glb")
    folder = "SkeletalMeshes" if kind == u.SkeletalMesh else "StaticMeshes"
    path = f"{DEST}/{name}/{folder}/{name}"
    local = WORK.parents[1]/"Content"/(path.removeprefix("/Game/")+".uasset")
    if local.is_file() and local.stat().st_mtime >= filename.stat().st_mtime:
        mesh = LIB.load_asset(path)
    else:
        task = u.AssetImportTask()
        task.filename = str(filename)
        task.destination_path = DEST
        task.automated = True
        task.replace_existing = True
        task.save = False
        TOOLS.import_asset_tasks([task])
        mesh = next((a for a in task.get_objects() if isinstance(a,kind)),None)
    if not mesh:
        raise RuntimeError(f"Missing mesh {name}")
    if kind == u.SkeletalMesh:
        original = LIB.load_asset(ROOT+"/SM_ShorePhotographer/StaticMeshes/SM_ShorePhotographer")
        sources = {str(s.material_slot_name):s.material_interface for s in original.static_materials}
        slots = list(mesh.materials)
        for slot in slots:
            material = sources[str(slot.material_slot_name)]
            if isinstance(material,u.Material):
                material.set_editor_property("used_with_skeletal_mesh",True)
                LIB.save_loaded_asset(material,True)
            slot.set_editor_property("material_interface",material)
        mesh.set_editor_property("materials",slots)
        for slot in mesh.materials:
            if slot.material_interface != sources[str(slot.material_slot_name)]:
                raise RuntimeError(f"Lost assignment on {slot.material_slot_name}")
        mesh.set_editor_property("physics_asset",None)
        save(mesh.skeleton)
    else:
        nanite = mesh.get_editor_property("nanite_settings")
        nanite.set_editor_property("enabled",False)
        mesh.set_editor_property("nanite_settings",nanite)
        for i,slot in enumerate(mesh.static_materials):
            if str(slot.material_slot_name)=="Display":
                mesh.set_material(i,phone_screen())
            else:
                save(slot.material_interface)
    save(mesh)
    return mesh


def sequence(mesh, name, clip, dest=DEST, prefix="Citizen"):
    asset_name = "A_"+prefix+"_"+name
    path = dest+"/"+asset_name
    if LIB.does_asset_exist(path):
        anim = LIB.load_asset(path)
        if anim.get_editor_property("skeleton") != mesh.skeleton:
            raise RuntimeError(f"Different skeleton on {name}")
    else:
        factory = u.AnimSequenceFactory()
        factory.set_editor_property("target_skeleton",mesh.skeleton)
        factory.set_editor_property("preview_skeletal_mesh",mesh)
        anim = TOOLS.create_asset(asset_name,dest,u.AnimSequence,factory)
    controller = anim.controller
    controller.open_bracket("Build "+name,False)
    frames = clip["frames"]
    scale = [u.Vector(1,1,1)]*(frames+1)
    try:
        controller.remove_all_bone_tracks(False)
        controller.set_frame_rate(u.FrameRate(clip["fps"],1),False)
        controller.set_number_of_frames(u.FrameNumber(frames),False)
        for bone,keys in clip["tracks"].items():
            if len(keys)!=frames+1 or not controller.add_bone_curve(bone,False):
                raise RuntimeError(f"Invalid bone track {bone} in {name}")
            pos = [u.Vector(*key[:3]) for key in keys]
            rot = [u.Quat(*key[3:]) for key in keys]
            if not controller.set_bone_track_keys(bone,pos,rot,scale,False):
                raise RuntimeError(f"Failed to animate {name} on {bone}")
    finally:
        controller.close_bracket(False)
    if abs(anim.get_play_length()-frames/clip["fps"])>.001:
        raise RuntimeError(f"Invalid length on {name}")
    save(anim)
    u.log(f"CITIZEN_CLIP {name} frames={frames} seconds={anim.get_play_length():.3f}")


def run():
    import_mesh("SM_Phone",u.StaticMesh)
    mesh = import_mesh("SK_Photographer",u.SkeletalMesh)
    names = set(map(str,mesh.skeleton.get_reference_pose().get_bone_names()))
    data = json.loads((WORK/"CitizenClips.json").read_text(encoding="utf-8"))
    for name,clip in data.items():
        if names!=set(clip["tracks"]):
            raise RuntimeError(f"Skeleton differs from {name} tracks")
        sequence(mesh,name,clip)
    u.log(f"CITIZEN_MOTION built {len(data)} sequences on {len(names)} bones")


if __name__=="__main__":
    run()
