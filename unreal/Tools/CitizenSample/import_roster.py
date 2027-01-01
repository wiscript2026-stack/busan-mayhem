"""UE editor commandlet. Build the game assets without loading the full study at runtime."""
import json
import sys
from pathlib import Path

import unreal as u

sys.path.insert(0,str(Path(__file__).resolve().parent))
from import_motion import LIB, TOOLS, WORK, save, sequence

DEST="/Game/Citizens"
EDIT=u.MaterialEditingLibrary
MP=u.MaterialProperty


def imported(filename, kind):
    src=WORK/filename
    path=DEST+"/"+src.stem
    if kind==u.SkeletalMesh:
        path+="/SkeletalMeshes/"+src.stem
    elif kind==u.StaticMesh:
        path+="/StaticMeshes/"+src.stem
    local=WORK.parents[1]/"Content"/(path.removeprefix("/Game/")+".uasset")
    if local.exists() and local.stat().st_mtime>=src.stat().st_mtime:
        return LIB.load_asset(path)
    task=u.AssetImportTask()
    task.filename=str(src)
    task.destination_path=DEST
    task.automated=True
    task.replace_existing=True
    task.save=False
    TOOLS.import_asset_tasks([task])
    item=next((obj for obj in task.get_objects() if isinstance(obj,kind)),None)
    if not item:
        raise RuntimeError("No "+path)
    return item


def material(name):
    path=DEST+"/M_"+name
    mat=LIB.load_asset(path) if LIB.does_asset_exist(path) else TOOLS.create_asset(
        "M_"+name,DEST,u.Material,u.MaterialFactoryNew())
    EDIT.delete_all_material_expressions(mat)
    mat.set_editor_property("used_with_skeletal_mesh",True)
    return mat


def output(mat,prop,code,inputs,y,vector=False):
    node=EDIT.create_material_expression(mat,u.MaterialExpressionCustom,-360,y)
    args=[]
    for name,_,_ in inputs:
        pin=u.CustomInput()
        pin.set_editor_property("input_name",name)
        args.append(pin)
    node.set_editor_property("inputs",args)
    node.set_editor_property("code","return "+code+";")
    node.set_editor_property("output_type",u.CustomMaterialOutputType.CMOT_FLOAT3 if vector
                             else u.CustomMaterialOutputType.CMOT_FLOAT1)
    for name,other,pin in inputs:
        if not EDIT.connect_material_expressions(other,pin,node,name):
            raise RuntimeError(name)
    if not EDIT.connect_material_property(node,"",prop):
        raise RuntimeError(str(prop))
    return node


def fabric():
    m=material("StreetFabric")
    args=[]
    for i,key in enumerate(["Weave","DyeRG","FinishBR"]):
        coord=EDIT.create_material_expression(m,u.MaterialExpressionTextureCoordinate,-800,-350+160*i)
        coord.set_editor_property("coordinate_index",i)
        args.append((key,coord,""))
    nap=EDIT.create_material_expression(m,u.MaterialExpressionTextureSample,-790,175)
    nap.set_editor_property("texture",LIB.load_asset("/Game/CitizenSample/T_Photographer_Melton"))
    nap.set_editor_property("sampler_type",u.MaterialSamplerType.SAMPLERTYPE_LINEAR_COLOR)
    coord=EDIT.create_material_expression(m,u.MaterialExpressionTextureCoordinate,-1120,175)
    coord.set_editor_property("u_tiling",.104)
    coord.set_editor_property("v_tiling",.104)
    EDIT.connect_material_expressions(coord,"",nap,"UVs")
    fiber=("ThreadData",nap,"RGB")
    output(m,MP.MP_BASE_COLOR,"float3(DyeRG,FinishBR.x) * (.73+.54*ThreadData.r)",args[1:]+[fiber],-310,True)
    output(m,MP.MP_ROUGHNESS,"abs(FinishBR.y)",args[2:],-100)
    output(m,MP.MP_METALLIC,"step(FinishBR.y,-.01)",args[2:],80)
    output(m,MP.MP_SPECULAR,"lerp(.235,.53,step(FinishBR.y,-.01))",args[2:],180)
    output(m,MP.MP_NORMAL,
           "normalize(float3((ThreadData.gb-.5)*.95+.05*sin(Weave*29.0)*saturate(1-fwidth(Weave)*9.0),1))",
           args[:1]+[fiber],310,True)
    EDIT.recompile_material(m)
    save(m)
    return m


def skin(name,tex,hand=False):
    m=material(name)
    m.set_editor_property("shading_model",u.MaterialShadingModel.MSM_SUBSURFACE_PROFILE)
    sample=EDIT.create_material_expression(m,u.MaterialExpressionTextureSample,-720,-120)
    sample.set_editor_property("texture",tex)
    output(m,MP.MP_BASE_COLOR,"Albedo * float3(.27,.19,.17)" if hand else "Albedo",
           [("Albedo",sample,"RGB")],-100,True)
    output(m,MP.MP_ROUGHNESS,".58",[],80)
    output(m,MP.MP_SPECULAR,".31",[],200)
    output(m,MP.MP_OPACITY,".90",[],320)
    EDIT.recompile_material(m)
    save(m)
    return m


def local_portrait():
    diffuse=imported("T_MinjunPortrait.jpg",u.Texture2D)
    diffuse.set_editor_property("lod_group",u.TextureGroup.TEXTUREGROUP_CHARACTER)
    diffuse.set_editor_property("srgb",True)
    save(diffuse)
    normal=imported("T_MinjunNormal.jpg",u.Texture2D)
    normal.set_editor_property("compression_settings",u.TextureCompressionSettings.TC_NORMALMAP)
    normal.set_editor_property("srgb",False)
    normal.set_editor_property("flip_green_channel",True)
    normal.set_editor_property("lod_group",u.TextureGroup.TEXTUREGROUP_CHARACTER_NORMAL_MAP)
    save(normal)
    m=material("MinjunPortrait")
    m.set_editor_property("shading_model",u.MaterialShadingModel.MSM_SUBSURFACE_PROFILE)
    a=EDIT.create_material_expression(m,u.MaterialExpressionTextureSample,-950,-550)
    a.set_editor_property("texture",diffuse)
    b=EDIT.create_material_expression(m,u.MaterialExpressionTextureSample,-950,540)
    b.set_editor_property("texture",normal)
    b.set_editor_property("sampler_type",u.MaterialSamplerType.SAMPLERTYPE_NORMAL)
    coords=[]
    for i,key in enumerate(["Comb","Features"],1):
        coord=EDIT.create_material_expression(m,u.MaterialExpressionTextureCoordinate,-950,-210+170*i)
        coord.set_editor_property("coordinate_index",i)
        coords.append((key,coord,""))
    # UV1 is a continuous comb field across atlas seams, UV2 separates eye
    # glints and the back of the neck. Filter fine strands at screen distance.
    grain=EDIT.create_material_expression(m,u.MaterialExpressionTextureSample,-950,236)
    grain.set_editor_property("texture",LIB.load_asset("/Game/CitizenSample/T_Photographer_Melton"))
    grain.set_editor_property("sampler_type",u.MaterialSamplerType.SAMPLERTYPE_LINEAR_COLOR)
    detail=EDIT.create_material_expression(m,u.MaterialExpressionTextureCoordinate,-1210,236)
    detail.set_editor_property("u_tiling",2.75)
    detail.set_editor_property("v_tiling",2.75)
    EDIT.connect_material_expressions(detail,"",grain,"UVs")
    args=[("Albedo",a,"RGB")]+coords
    hair="(saturate(Comb.y)*(1-smoothstep(.037,.135,Albedo.r)))"
    fibre="(1.0 + .23*sin(Comb.x*6.7) + .36*cos(Comb.x*34.1)*saturate(1-fwidth(Comb.x)*5) + .24*sin(Comb.x*86.7)*saturate(1-fwidth(Comb.x)*13))"
    pigment="lerp(Albedo*float3(.77,.72,.69),float3(.016,.0145,.014)*max(.4,Comb.y-1.6),step(1.4,Comb.y))"
    skinColour="lerp(Albedo*float3(.79,.753,.72),float3(.442,.26,.19),Features.y)*(.845+.30*Grain.r)"
    output(m,MP.MP_BASE_COLOR,"lerp("+skinColour+","+pigment+"*"+fibre+","+hair+")",
           args+[("Grain",grain,"RGB")],-460,True)
    output(m,MP.MP_ROUGHNESS,"lerp(.531-.39*Features.x,.545+.039*sin(Comb.x*5.9),"+hair+")",args,-190)
    output(m,MP.MP_SPECULAR,".302+.53*Features.x-.095*"+hair,args,0)
    output(m,MP.MP_OPACITY,"lerp(.88,1.0,"+hair+")",args,150)
    output(m,MP.MP_NORMAL,"normalize(Detail+float3((Grain.gb-.5)*.41,0))",
           [("Detail",b,"RGB"),("Grain",grain,"RGB")],350,True)
    EDIT.recompile_material(m)
    save(m)
    return m


def combed_hair():
    # A single skinned material for strands and covered roots. Keep the
    # separate groom / turntable study and its materials unchanged.
    m=material("GaeunHair")
    m.set_editor_property("blend_mode",u.BlendMode.BLEND_MASKED)
    m.set_editor_property("two_sided",True)
    m.set_editor_property("opacity_mask_clip_value",.29)
    atlas=EDIT.create_material_expression(m,u.MaterialExpressionTextureSample,-950,-320)
    atlas.set_editor_property("texture",LIB.load_asset("/Game/CitizenSample/T_Photographer_Fibers"))
    atlas.set_editor_property("sampler_type",u.MaterialSamplerType.SAMPLERTYPE_LINEAR_COLOR)
    comb=EDIT.create_material_expression(m,u.MaterialExpressionTextureCoordinate,-950,40)
    comb.set_editor_property("coordinate_index",1)
    fibers=[("Fiber",atlas,"RGB")]
    mix=("Comb",comb,"")
    output(m,MP.MP_BASE_COLOR,"lerp(float3(.014,.0079,.0049),float3(.092,.052,.029),"
           "pow(saturate(Fiber.r),1.32))*Comb.y",fibers+[mix],-470,True)
    output(m,MP.MP_ROUGHNESS,".423+.15*Fiber.b",fibers,-320)
    output(m,MP.MP_SPECULAR,".122+.112*Fiber.r",fibers,-180)
    output(m,MP.MP_NORMAL,"normalize(float3((Fiber.g-.5)*.26+(Fiber.r-.5)*.14,0,1))",fibers,-45,True)
    output(m,MP.MP_TANGENT,"normalize(float3((Fiber.g-.5)*.38,1,.03))",fibers,90,True)
    output(m,MP.MP_OPACITY_MASK,"saturate(Comb.x+Coverage)",[mix,("Coverage",atlas,"A")],225)
    node=EDIT.create_material_expression(m,u.MaterialExpressionConstant,-360,350)
    node.r=.66
    EDIT.connect_material_property(node,"",MP.MP_ANISOTROPY)
    EDIT.recompile_material(m)
    save(m)
    return m


def run():
    local_only="-MinjunOnly" in u.SystemLibrary.get_command_line()
    outfits_only="-OutfitsOnly" in u.SystemLibrary.get_command_line()
    # Keep only the small lighting probes in the always-cooked roster folder.
    for probe in ("TC_ShoreDay","TC_ShoreDusk"):
        if not LIB.does_asset_exist(DEST+"/"+probe):
            save(LIB.duplicate_asset("/Game/CitizenSample/"+probe,DEST+"/"+probe))
    original=LIB.load_asset("/Game/CitizenSample/SM_ShorePhotographer/StaticMeshes/SM_ShorePhotographer")
    surfaces={str(s.material_slot_name):s.material_interface for s in original.static_materials}
    if local_only or outfits_only:
        surfaces["StreetFabric"]=LIB.load_asset(DEST+"/M_StreetFabric")
    else:
        tex=imported("T_RunnerPortrait.png",u.Texture2D)
        tex.set_editor_property("lod_group",u.TextureGroup.TEXTUREGROUP_CHARACTER)
        tex.set_editor_property("srgb",True)
        save(tex)
        surfaces.update(StreetFabric=fabric(),RunnerPortrait=skin("RunnerPortrait",tex))
        palm=skin("RunnerHand",LIB.load_asset("/Game/CitizenSample/T_Photographer_Hand"),True)
    surfaces["MinjunPortrait"]=LIB.load_asset(DEST+"/M_MinjunPortrait") if outfits_only else local_portrait()
    if not local_only:
        surfaces["GaeunHair"]=combed_hair()
    for name in (("Minjun",) if local_only else ("Gaeun","Minjun") if outfits_only else ("Runner","Gaeun","Minjun")):
        mesh=imported("SK_"+name+".glb",u.SkeletalMesh)
        slots=list(mesh.materials)
        for slot in slots:
            key=str(slot.material_slot_name)
            source=palm if key=="PhotographerHand" and name=="Runner" else surfaces[key]
            if not source:
                raise RuntimeError("Missing surface "+key)
            slot.set_editor_property("material_interface",source)
        mesh.set_editor_property("materials",slots)
        mesh.set_editor_property("physics_asset",None)
        if not u.SkeletalMeshEditorSubsystem.regenerate_lod(mesh,3,False,False):
            raise RuntimeError("Failed to build detail levels for "+name)
        if name=="Minjun":
            runner=LIB.load_asset(DEST+"/SK_Runner/SkeletalMeshes/SK_Runner_Skeleton")
            if not runner or list(mesh.skeleton.get_reference_pose().get_bone_names())!=list(runner.get_reference_pose().get_bone_names()):
                raise RuntimeError("Runner skeleton mismatch")
            if mesh.skeleton!=runner:
                mesh.skeleton=runner
        else:
            save(mesh.skeleton)
        save(mesh)
        data=json.loads((WORK/(name+"Clips.json")).read_text(encoding="utf-8"))
        names=set(map(str,mesh.skeleton.get_reference_pose().get_bone_names()))
        for action,clip in data.items():
            if names!=set(clip["tracks"]):
                raise RuntimeError(name+" does not implement the shared skeleton")
            if name=="Minjun" or outfits_only:
                anim=LIB.load_asset(DEST+("/A_Runner_" if name=="Minjun" else "/A_Gaeun_")+action)
                if not anim or anim.get_editor_property("skeleton")!=mesh.skeleton:
                    raise RuntimeError("Missing compatible motion "+name+" "+action)
            else:
                sequence(mesh,action,clip,DEST,name)
        u.log(f"CITIZEN_ROSTER {name} {len(slots)} sections, {len(names)} joints, {len(data)} actions")
    u.log("CITIZEN_ROSTER done")


if __name__=="__main__":
    run()
