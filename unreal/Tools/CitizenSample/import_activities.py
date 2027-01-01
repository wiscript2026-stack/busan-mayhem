"""Incremental UE import. Only saves the flask and the new street clips."""
import json
import sys
from pathlib import Path

import unreal as u

sys.path.insert(0,str(Path(__file__).resolve().parent))
from import_roster import DEST, EDIT, LIB, MP, WORK, imported, material, output, save, sequence


def flask():
    mesh = imported("SM_Flask.glb",u.StaticMesh)
    mat = material("Flask")
    channels = []
    for i,name in enumerate(("Wrap","DyeRG","FinishBR")):
        node = EDIT.create_material_expression(mat,u.MaterialExpressionTextureCoordinate,-800,-220+165*i)
        node.set_editor_property("coordinate_index",i)
        channels.append((name,node,""))
    # A repeating sunrise and two wave crests around the lower part of the
    # bottle. The artwork stays readable from both sides of a moving hand.
    ink = output(mat,MP.MP_BASE_COLOR,"float3(DyeRG,FinishBR.x)",channels,-240,True)
    ink.set_editor_property("code","""
        float3 base = float3(DyeRG,FinishBR.x);
        float h = Wrap.y*22-10;
        float a = Wrap.x*12.56637;
        float aa = max(.025, fwidth(h)*.55);
        float2 p = float2((frac(Wrap.x*2+.5)-.5)*9.94,h+6);
        float d = length(p);
        float wave = h+6.64-.42*sin(a*2);
        float crest = abs(wave+.60)-.115;
        float edge = abs(wave)-.18;
        float3 sun = lerp(float3(.99,.21,.029),base,smoothstep(1.06-aa,1.06+aa,d));
        float3 print = lerp(float3(.96,.92,.78),sun,smoothstep(-aa,aa,min(crest,edge)));
        return lerp(base,print,step(-8.45,h)*step(h,-4.55));
    """)
    output(mat,MP.MP_ROUGHNESS,"FinishBR.y",channels[2:],100)
    EDIT.recompile_material(mat)
    save(mat)
    mesh.set_material(0,mat)
    nanite = mesh.get_editor_property("nanite_settings")
    nanite.set_editor_property("enabled",False)
    mesh.set_editor_property("nanite_settings",nanite)
    save(mesh)
    u.log(f"CITIZEN_FLASK {mesh.get_path_name()} {len(mesh.static_materials)} section")


def run():
    flask()
    for name in ("Gaeun","Runner","Minjun"):
        mesh = LIB.load_asset(f"{DEST}/SK_{name}/SkeletalMeshes/SK_{name}")
        names = set(map(str,mesh.skeleton.get_reference_pose().get_bone_names()))
        data = json.loads((WORK/(name+"Activities.json")).read_text(encoding="utf-8"))
        for action,clip in data.items():
            if set(clip["tracks"])!=names:
                raise RuntimeError("Unexpected rig for "+name)
            sequence(mesh,action,clip,DEST,name)
    u.log("CITIZEN_ACTIVITIES done")


if __name__=="__main__":
    run()
