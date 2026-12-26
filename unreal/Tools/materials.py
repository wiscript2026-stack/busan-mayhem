"""Run with UnrealEditor-Cmd -run=pythonscript. Generate materials for both editor and game."""
from pathlib import Path
import base64
import json
import math
import random
import shutil
import struct
import wave
import zlib
import unreal as u

ROOT = Path(u.Paths.convert_relative_path_to_full(u.Paths.project_dir()))
ART = ROOT.parent / "native/art"
ASSETS = u.AssetToolsHelpers.get_asset_tools()
EDIT = u.MaterialEditingLibrary
LIB = u.EditorAssetLibrary
MP = u.MaterialProperty
F1 = u.CustomMaterialOutputType.CMOT_FLOAT1
F2 = u.CustomMaterialOutputType.CMOT_FLOAT2
F3 = u.CustomMaterialOutputType.CMOT_FLOAT3


def import_texture(source, name, kind):
    # Interchange may derive its asset name from the source even for automated tasks.
    staged=ROOT/"Intermediate/BusanImport"/(name+source.suffix.lower())
    if source != staged:
        shutil.copyfile(source, staged)
    task = u.AssetImportTask()
    task.filename = str(staged)
    task.destination_path = "/Game/Busan/Textures"
    task.destination_name = name
    task.automated = True
    task.replace_existing = True
    task.save = True
    ASSETS.import_asset_tasks([task])
    texture = LIB.load_asset("/Game/Busan/Textures/" + name)
    if not texture:
        raise RuntimeError(f"Texture import failed: {name}")
    if kind == "normal":
        texture.set_editor_property("compression_settings", u.TextureCompressionSettings.TC_NORMALMAP)
        texture.set_editor_property("srgb", False)
        texture.set_editor_property("flip_green_channel", True)
    elif kind == "mask":
        texture.set_editor_property("compression_settings", u.TextureCompressionSettings.TC_MASKS)
        texture.set_editor_property("srgb", False)
        texture.set_editor_property("address_x", u.TextureAddress.TA_CLAMP)
        texture.set_editor_property("address_y", u.TextureAddress.TA_CLAMP)
        texture.set_editor_property("power_of_two_mode", u.TexturePowerOfTwoSetting.STRETCH_TO_POWER_OF_TWO)
        texture.set_editor_property("max_texture_size", 4096)
    LIB.save_loaded_asset(texture, False)
    return texture


def material(name):
    path = "/Game/Busan/Materials"
    asset = LIB.load_asset(path+"/M_"+name) if LIB.does_asset_exist(path+"/M_"+name) else None
    if not asset:
        asset = ASSETS.create_asset("M_"+name, path, u.Material, u.MaterialFactoryNew())
    EDIT.delete_all_material_expressions(asset)
    return asset


def node(m, cls, x, y):
    return EDIT.create_material_expression(m, cls, x, y)


def connect(a, out, b, pin):
    if not EDIT.connect_material_expressions(a, out, b, pin):
        raise RuntimeError(f"Could not connect {a.get_name()} to {b.get_name()}.{pin}")


def output(n, prop, channel=""):
    if not EDIT.connect_material_property(n, channel, prop):
        raise RuntimeError(f"Could not connect material property {prop}")


def custom(m, name, inputs, code, typ, x, y):
    n = node(m, u.MaterialExpressionCustom, x, y)
    n.set_editor_property("description", name)
    n.set_editor_property("output_type", typ)
    n.set_editor_property("code", code)
    pins = []
    for key in inputs:
        pin = u.CustomInput()
        pin.set_editor_property("input_name", key)
        pins.append(pin)
    n.set_editor_property("inputs", pins)
    for key, source in inputs.items():
        connect(source, "", n, key)
    return n


def scalar(m, name, value, x, y):
    n = node(m, u.MaterialExpressionScalarParameter, x, y)
    n.set_editor_property("parameter_name", name)
    n.set_editor_property("default_value", value)
    return n


def sample(m, texture, coordinates, kind, y):
    n = node(m, u.MaterialExpressionTextureSample, -550, y)
    n.texture = texture
    n.sampler_type = {"color":u.MaterialSamplerType.SAMPLERTYPE_COLOR,
                      "normal":u.MaterialSamplerType.SAMPLERTYPE_NORMAL,
                      "mask":u.MaterialSamplerType.SAMPLERTYPE_MASKS}[kind]
    connect(coordinates, "", n, "UVs")
    return n


def finish(m):
    EDIT.recompile_material(m)
    if not LIB.save_loaded_asset(m, False):
        raise RuntimeError("Failed to save " + m.get_name())


def facade():
    m = material("Facade")
    uv = node(m,u.MaterialExpressionTextureCoordinate,-1300,-100)
    style = node(m,u.MaterialExpressionVertexColor,-1300,80)
    concrete = sample(m, textures["Concrete"], uv, "color", 430)
    night = scalar(m,"Night",0,-900,650)
    mask = custom(m,"Window frames",{"UV":uv,"Style":style},"""
float2 e = 0.5 - abs(frac(UV)-0.5);
float2 aa = clamp(fwidth(UV)*0.65,0.001,0.22);
float tower = step(0.2,Style.r)*(1-step(0.46,Style.r));
float2 trim = lerp(float2(.075,.15),float2(.025,.075),tower);
float2 pane = smoothstep(trim-aa,trim+aa,e);
float mullion = smoothstep(.014-aa.x,.02+aa.x,abs(frac(UV.x)-.5));
return pane.x*pane.y*mullion*(1-step(.70,Style.r))*(1-Style.b);
""",F1,-400,-230)
    color = custom(m,"Concrete, glass and roof",{"Style":style,"UV":uv,"Pane":mask,"Stone":concrete},"""
float s=Style.g; float row=frac(sin(dot(floor(UV),float2(12.9,78.2))+s*178.4)*4375.4);
float3 wall=lerp(float3(.20,.18,.15),float3(.52,.53,.50),s)*(.6+.72*Stone.r);
float3 glass=lerp(float3(.035,.095,.145),float3(.11,.22,.24),s)*(.80+row*.21);
float3 roof=lerp(float3(.10,.14,.13),float3(.26,.27,.26),s)*(.75+.5*Stone.r);
return lerp(lerp(wall,glass,Pane),roof,Style.b);
""",F3,-40,-300)
    output(color,MP.MP_BASE_COLOR)
    output(custom(m,"Glass polish",{"Pane":mask},"return lerp(.83,.16,Pane);",F1,-40,-50),MP.MP_ROUGHNESS)
    output(custom(m,"Glass specular",{"Pane":mask},"return .08+.34*Pane;",F1,-40,100),MP.MP_METALLIC)
    output(custom(m,"Occupied rooms",{"UV":uv,"Pane":mask,"Style":style,"Night":night},"""
float r=frac(sin(dot(floor(UV)+Style.g*51.,float2(17.3,37.7)))*24561.1);
return Night*Pane*smoothstep(.67,.78,r)*lerp(float3(.9,.4,.12),float3(.50,.70,1.),r)*2.;
""",F3,-40,270),MP.MP_EMISSIVE_COLOR)
    finish(m)


def ground():
    m = material("Ground")
    uv = node(m,u.MaterialExpressionTextureCoordinate,-1500,0)
    cover = sample(m,textures["Surface"],uv,"mask",-360)
    fine = custom(m,"Five metre texture repeat",{"UV":uv},"return UV*float2(1120.,860.);",F2,-1050,120)
    samples = {}
    for i,k in enumerate(("Concrete","Asphalt","Sand","ConcreteN","AsphaltN","SandN")):
        samples[k]=sample(m,textures[k],fine,"normal" if k.endswith("N") else "color",i*180)
    common={"Mask":cover,"UV":uv}
    weights="""
float inside=step(max(abs(UV.x-.5),abs(UV.y-.5)),.5);
float road=smoothstep(.48,.58,Mask.r)*inside;
float sand=smoothstep(.10,.9,Mask.b)*inside;
float green=max(1-inside,smoothstep(.25,.78,Mask.g)*inside);
"""
    output(custom(m,"Land cover",{**common,**{k:samples[k] for k in ("Concrete","Asphalt","Sand")}},
        weights+"""float3 lawn=lerp(float3(.035,.059,.027),float3(.18,.23,.105),Concrete.r);
return lerp(lerp(lerp(Concrete.rgb*.68,lawn,green),Sand.rgb,sand),Asphalt.rgb*.53,road);""",
        F3,0,-200),MP.MP_BASE_COLOR)
    output(custom(m,"Surface normals",{**common,**{k:samples[k] for k in ("ConcreteN","AsphaltN","SandN")}},
        weights+"return normalize(lerp(lerp(ConcreteN,SandN,sand),AsphaltN,road));",F3,0,70),MP.MP_NORMAL)
    output(scalar(m,"Roughness",.82,0,290),MP.MP_ROUGHNESS)
    finish(m)


def crowd_material():
    m=material("Crowd")
    EDIT.set_material_usage(m,u.MaterialUsage.MATUSAGE_INSTANCED_STATIC_MESHES)
    uv=node(m,u.MaterialExpressionTextureCoordinate,-760,40)
    base=node(m,u.MaterialExpressionVertexColor,-760,-100)
    data={}
    for i,key in enumerate(("Phase","Pace","Talking","Dye")):
        n=node(m,u.MaterialExpressionPerInstanceCustomData,-760,200+100*i)
        n.set_editor_property("data_index",i)
        data[key]=n
    palette="""const float3 dyes[14]={float3(.056,.19,.32),float3(.71,.174,.08),float3(.72,.75,.7),
float3(.049,.324,.266),float3(.031,.045,.065),float3(.79,.413,.058),float3(.39,.071,.082),
float3(.31,.46,.61),float3(.29,.22,.414),float3(.762,.358,.32),float3(.17,.235,.105),
float3(.138,.168,.203),float3(.565,.421,.241),float3(.873,.786,.602)};
return UV.y>.5 ? Base.rgb*dyes[clamp(int(Dye+.1),0,13)] : Base.rgb;"""
    output(custom(m,"Original clothing dyes",{"UV":uv,"Base":base,"Dye":data["Dye"]},palette,F3,-100,-240),MP.MP_BASE_COLOR)
    local=node(m,u.MaterialExpressionPreSkinnedPosition,-760,670)
    pose=node(m,u.MaterialExpressionTextureObject,-850,820)
    pose.set_editor_property("texture",textures["CitizenFalls"])
    pose.set_editor_property("sampler_type",u.MaterialSamplerType.SAMPLERTYPE_LINEAR_COLOR)
    row=node(m,u.MaterialExpressionPerInstanceCustomData,-850,950)
    row.set_editor_property("data_index",4)
    anim=custom(m,"Sidewalk gait",{"UV":uv,"LocalCm":local,"Poses":pose,"Row":row,**{k:data[k] for k in ("Phase","Pace","Talking")}},"""
struct Hinges {
    float2 rot(float2 v,float a){float s,c; sincos(a,s,c);return float2(c*v.x-s*v.y,s*v.x+c*v.y);}
    float3 bend(float3 p,float2 axis,float a){p.yz=axis+rot(p.yz-axis,a);return p;}
} h;
float3 p=float3(LocalCm.y,LocalCm.z,-LocalCm.x)*.01, rest=p;
float limb=abs(UV.x),side=sign(UV.x),swing=sin(Phase),walk=min(1.,Pace),run=max(0.,Pace-1.);
if(Row>=1.) {
    int joint=limb<.5?0:limb>5.5?1:1+int(limb+.1)+(side>0.?5:0);
    float3 result=0.;
    for(int i=0;i<3;i++){
        int x=(joint*3+i)*2;
        float4 a=Poses.Load(int3(x,int(Row-1.),0)),b=Poses.Load(int3(x+1,int(Row-1.),0));
        float4 coeff=(round(a*255.)*256.+round(b*255.))*(64./65535.)-32.;
        result[i]=dot(coeff,float4(p,1.));
    }
    float3 d=result-rest;return float3(-d.z,d.x,d.y)*100.;
}
if (limb>.5 && limb<3.5){
    float lift=max(0.,side*cos(Phase));
    float thigh=(.407+.326*run)*swing*side*walk+lift*.24*walk,knee=-(.102+lift*(.64+.52*run))*walk;
    if(limb>2.5)p=h.bend(p,float2(.113,0),-(thigh+knee)*.75);
    if(limb>1.5)p=h.bend(p,float2(.477,-.012),knee);
    p=h.bend(p,float2(.875,0),thigh);
} else {
    if(limb>3.5 && limb<5.5){
        float gesture=Talking>.5 ? .54+.32*sin(Phase*5.2+side*1.8)+.13*cos(Phase*8.3) : 0.;
        if(limb>4.5)p=h.bend(p,float2(1.024,0),.14+walk*.21+run*.79+gesture*1.15);
        p=h.bend(p,float2(1.319,0),-.106-(.35+.51*run)*swing*walk*side-.21*run+gesture*.55);
        float2 pivot=float2(.215*side,1.319);
        p.xy=pivot+h.rot(p.xy-pivot,side*(.067+.06*walk));
    }
    if(limb>5.5)p=h.bend(p,float2(1.42,0),.12*run+.024*sin(Phase*.5));
    p=h.bend(p,float2(.875,0),-.047*walk-.253*run+.014*cos(Phase*2.));
}
p.y+=walk*((.044+.079*run)*swing*swing-.038)+.004*sin(Phase*.53);
float3 d=p-rest;
return float3(-d.z,d.x,d.y)*100.;""",F3,-290,430)
    world=node(m,u.MaterialExpressionTransform,0,430)
    world.set_editor_property("transform_source_type",u.MaterialVectorCoordTransformSource.TRANSFORMSOURCE_INSTANCE)
    world.set_editor_property("transform_type",u.MaterialVectorCoordTransform.TRANSFORM_WORLD)
    connect(anim,"",world,"Input")
    output(world,MP.MP_WORLD_POSITION_OFFSET)
    output(scalar(m,"Roughness",.77,-200,0),MP.MP_ROUGHNESS)
    finish(m)


def coastal_sky():
    m=material("CoastalSky")
    m.set_editor_property("shading_model",u.MaterialShadingModel.MSM_UNLIT)
    m.set_editor_property("two_sided",True)
    m.set_editor_property("is_sky",True)
    view=node(m,u.MaterialExpressionCameraVectorWS,-1200,0)
    hour=scalar(m,"Hour",1,-1200,180)
    ray=custom(m,"Original panorama orientation",{"View":view,"Hour":hour},"""
float3 dir=normalize(float3(-View.y,-View.z,View.x));
float a=Hour<.5?2.04:Hour<1.5?2.39:0.;
return float3(cos(a)*dir.x-sin(a)*dir.z,dir.y,sin(a)*dir.x+cos(a)*dir.z);""",F3,-960,0)
    uv=custom(m,"Spherical texture coordinates",{"Ray":ray},
        "return float2(frac(atan2(Ray.x,-Ray.z)/(2.*3.14159265)),acos(clamp(Ray.y,-1.,1.))/3.14159265);",F2,-750,0)
    samples={}
    for i,name in enumerate(("Day","Dusk")):
        tex=textures[name]
        coord=uv
        if isinstance(tex,u.TextureCube):
            coord=custom(m,"Cube direction",{"Ray":ray},"return float3(-Ray.z,Ray.x,Ray.y);",F3,-750,200)
        n=node(m,u.MaterialExpressionTextureSample,-450,-120+i*200)
        n.texture=tex
        n.sampler_type=u.MaterialSamplerType.SAMPLERTYPE_LINEAR_COLOR
        connect(coord,"",n,"UVs")
        samples[name]=n
    output(custom(m,"Coastal daylight and night sky",{**samples,"Hour":hour,"Ray":ray},"""
if(Hour<.5)return max(0.,Day.rgb)*(.65*3200.);
if(Hour<1.5)return max(0.,Dusk.rgb)*(.28*1100.);
float alt=max(Ray.y,0.),zenith=smoothstep(0.,.75,alt);
float3 col=lerp(float3(.035,.072,.164),float3(.002,.006,.026),pow(zenith,.33));
col+=float3(.108,.074,.085)*exp(-14.*alt);
float d=length(Ray-normalize(float3(-.816,.27,-.51)));
float3 field=Ray*130.,p=frac(floor(field)*float3(.1031,.11369,.13787));
p+=dot(p,p.yzx+19.19);
float star=smoothstep(.992,1.,frac((p.x+p.y)*p.z))*(1.-smoothstep(.025,.22,length(frac(field)-.5)));
col+=float3(.64,.75,1.)*star*smoothstep(.04,.43,alt);
return col+float3(.67,.81,1.)*(.16*exp(-d*12.)+.55*exp(-d*54.)+2.4*(1.-smoothstep(.014,.0165,d)));
""",F3,0,0),MP.MP_EMISSIVE_COLOR)
    finish(m)


def contact_materials():
    for decal in (False,True):
        m=material("ContactDecal" if decal else "FootShadow")
        m.set_editor_property("blend_mode",u.BlendMode.BLEND_TRANSLUCENT)
        if decal:
            m.set_editor_property("material_domain",u.MaterialDomain.MD_DEFERRED_DECAL)
        else:
            m.set_editor_property("shading_model",u.MaterialShadingModel.MSM_UNLIT)
            m.set_editor_property("two_sided",True)
            EDIT.set_material_usage(m,u.MaterialUsage.MATUSAGE_INSTANCED_STATIC_MESHES)
        uv=node(m,u.MaterialExpressionTextureCoordinate,-800,100)
        if decal:
            tint=node(m,u.MaterialExpressionDecalColor,-800,250)
            opacity=custom(m,"Joint contact",{"UV":uv,"Alpha":tint},
                "return Alpha*(1.-smoothstep(0.,.5,length(UV-.5)));",F1,-290,100)
            connect(tint,"A",opacity,"Alpha")
            black=node(m,u.MaterialExpressionConstant3Vector,-290,-100)
            output(black,MP.MP_BASE_COLOR)
        else:
            opacity=custom(m,"Sole shadow",{"UV":uv},
                "return .42*(1.-smoothstep(.07,.5,length(UV-.5)));",F1,-290,100)
        output(opacity,MP.MP_OPACITY)
        finish(m)


def other_surfaces():
    contact_materials()
    crowd_material()
    m=material("ShopSign")
    m.set_editor_property("blend_mode",u.BlendMode.BLEND_MASKED)
    m.set_editor_property("two_sided",True)
    EDIT.set_material_usage(m,u.MaterialUsage.MATUSAGE_INSTANCED_STATIC_MESHES)
    uv=node(m,u.MaterialExpressionTextureCoordinate,-750,100)
    ink=sample(m,textures["ShopSigns"],uv,"mask",50)
    output(ink,MP.MP_OPACITY_MASK,"R")
    letters=node(m,u.MaterialExpressionVertexColor,-420,-160)
    output(letters,MP.MP_BASE_COLOR)
    output(custom(m,"Sign lettering",{"Letter":letters},"return Letter.rgb*.26;",F3,-150,60),MP.MP_EMISSIVE_COLOR)
    finish(m)
    m=material("Quest")
    tint=node(m,u.MaterialExpressionVertexColor,-400,0)
    uv=node(m,u.MaterialExpressionTextureCoordinate,-430,150)
    output(tint,MP.MP_BASE_COLOR)
    output(custom(m,"Lens and trim",{"Tint":tint,"UV":uv},"return Tint.rgb*UV.x;",F3,-80,120),MP.MP_EMISSIVE_COLOR)
    output(scalar(m,"Roughness",.38,-200,260),MP.MP_ROUGHNESS)
    output(scalar(m,"Metallic",.26,-200,390),MP.MP_METALLIC)
    finish(m)
    m=material("Resident")
    base=node(m,u.MaterialExpressionVertexColor,-650,0)
    uv=node(m,u.MaterialExpressionTextureCoordinate,-650,170)
    clothes=node(m,u.MaterialExpressionVectorParameter,-650,310)
    clothes.set_editor_property("parameter_name","Clothes")
    dye=custom(m,"Original jacket dye",{"Base":base,"UV":uv,"Dye":clothes},
        "return UV.y>.5 ? float3(.839,.831,.768)*Dye.rgb : Base.rgb;",F3,-180,10)
    output(dye,MP.MP_BASE_COLOR)
    output(custom(m,"Cloth ambient",{"Cloth":dye},"return Cloth*.047;",F3,-60,120),MP.MP_EMISSIVE_COLOR)
    output(scalar(m,"Roughness",.77,-200,290),MP.MP_ROUGHNESS)
    finish(m)
    m=material("Suit")
    tint=node(m,u.MaterialExpressionVertexColor,-650,0)
    uv=node(m,u.MaterialExpressionTextureCoordinate,-650,160)
    facing=node(m,u.MaterialExpressionFresnel,-650,310)
    facing.set_editor_property("exponent",3.0)
    facing.set_editor_property("base_reflect_fraction",0.0)
    output(tint,MP.MP_BASE_COLOR)
    output(custom(m,"Shell finish",{"UV":uv},"int f=int(UV.x+.1); return f==0?.79:f==2?.162:.35;",F1,-200,0),MP.MP_ROUGHNESS)
    output(custom(m,"Shell metal",{"UV":uv},"int f=int(UV.x+.1); return f==0?.035:f==2?.76:f==4?.25:.4;",F1,-200,140),MP.MP_METALLIC)
    output(custom(m,"Suit edge light",{"Tint":tint,"UV":uv,"Rim":facing},
           "int f=int(UV.x+.1); return Tint.rgb*(.046+(f==3?3.45:f==4?.148:0.))+float3(.043,.078,.119)*Rim;",F3,-200,300),MP.MP_EMISSIVE_COLOR)
    finish(m)
    m=material("Props")
    EDIT.set_material_usage(m, u.MaterialUsage.MATUSAGE_INSTANCED_STATIC_MESHES)
    vertex=node(m,u.MaterialExpressionVertexColor,-700,-200)
    channels={}
    for i,key in enumerate(("R","G","B")):
        n=node(m,u.MaterialExpressionPerInstanceCustomData,-700,i*140)
        n.set_editor_property("data_index",i)
        n.set_editor_property("const_default_value",1.0)
        channels[key]=n
    output(custom(m,"Object paint",{"Base":vertex,**channels},"return Base.rgb*float3(R,G,B);",F3,-160,0),MP.MP_BASE_COLOR)
    output(scalar(m,"Roughness",.62,-200,240),MP.MP_ROUGHNESS)
    finish(m)
    m=material("Leaves")
    EDIT.set_material_usage(m, u.MaterialUsage.MATUSAGE_INSTANCED_STATIC_MESHES)
    m.set_editor_property("blend_mode",u.BlendMode.BLEND_MASKED)
    m.set_editor_property("two_sided",True)
    m.set_editor_property("opacity_mask_clip_value",.21)
    uv=node(m,u.MaterialExpressionTextureCoordinate,-900,0)
    leaf=sample(m,textures["LeafMask"],uv,"mask",-290)
    output(leaf,MP.MP_OPACITY_MASK,"R")
    channels={}
    for i,key in enumerate(("R","G","B")):
        n=node(m,u.MaterialExpressionPerInstanceCustomData,-700,i*140)
        n.set_editor_property("data_index",i)
        n.set_editor_property("const_default_value",1.0)
        channels[key]=n
    output(custom(m,"Leaf colour",{"Leaf":leaf,**channels},"return float3(R,G,B)*(.55+.54*Leaf.r);",F3,-160,0),MP.MP_BASE_COLOR)
    position=node(m,u.MaterialExpressionWorldPosition,-700,420)
    time=node(m,u.MaterialExpressionTime,-700,560)
    output(custom(m,"Sea breeze",{"World":position,"Clock":time},
        "return float3(0.,.8*sin(World.y*.013-World.x*.01+Clock*1.64),0.);",F3,-200,430),MP.MP_WORLD_POSITION_OFFSET)
    output(scalar(m,"Roughness",.88,-200,240),MP.MP_ROUGHNESS)
    finish(m)
    m=material("Bridge")
    output(node(m,u.MaterialExpressionVertexColor,-300,0),MP.MP_BASE_COLOR)
    output(scalar(m,"Roughness",.48,-300,200),MP.MP_ROUGHNESS)
    finish(m)
    m=material("Paint")
    tint=node(m,u.MaterialExpressionVectorParameter,-400,0)
    tint.set_editor_property("parameter_name", "Tint")
    tint.set_editor_property("default_value", u.LinearColor(.45,.49,.53,1))
    output(tint,MP.MP_BASE_COLOR)
    glow=scalar(m,"Glow",0,-400,200)
    output(custom(m,"Beacon",{"Tint":tint,"Glow":glow},"return Tint.rgb*Glow;",F3,-50,160),MP.MP_EMISSIVE_COLOR)
    output(scalar(m,"Roughness",.48,-300,390),MP.MP_ROUGHNESS)
    finish(m)
    m=material("Sea")
    uv=node(m,u.MaterialExpressionTextureCoordinate,-900,0)
    time=node(m,u.MaterialExpressionTime,-900,200)
    normal=custom(m,"Wind ripples",{"UV":uv,"Clock":time},"""
float2 p=UV*12000.;
float fine=saturate(1./max(1.,length(fwidth(p))*1.9));
float a=cos(dot(p,float2(.76,.44))+Clock*1.7);
float b=cos(dot(p,float2(-.20,1.03))-Clock*1.1);
float c=cos(dot(p,float2(.16,.09))+Clock*.64);
return normalize(float3((.11*a-.04*b)*fine+.055*c,(.08*a+.14*b)*fine+.04*c,1));
""",F3,-300,0)
    output(normal,MP.MP_NORMAL)
    output(custom(m,"Deep coastal water",{"N":normal},"return lerp(float3(.009,.056,.086),float3(.018,.15,.17),saturate(.45+N.x*2.));",F3,-20,-200),MP.MP_BASE_COLOR)
    output(scalar(m,"Roughness",.15,-90,250),MP.MP_ROUGHNESS)
    output(scalar(m,"Specular",.72,-90,390),MP.MP_SPECULAR)
    finish(m)


def leaf_mask(path):
    pixels=bytearray(256*256)
    rand=random.Random(5283721)
    for branch in range(29):
        a=branch*2.4
        cx,cy=math.cos(a),math.sin(a)
        reach=rand.uniform(58,111)
        for t in range(int(reach)):
            pixels[int(128+cy*t)*256+int(128+cx*t)]=68
        for _ in range(14):
            d=a+rand.uniform(-1.6,1.6)
            ax,ay=math.cos(d),math.sin(d)
            r=rand.uniform(.32,1)*reach
            offset=rand.uniform(4,11)
            x,y=128+cx*r+ax*offset,128+cy*r+ay*offset
            size=rand.uniform(5,11)
            shade=rand.randint(98,255)
            for s in range(-int(size),int(size)+1):
                width=math.ceil((1-abs(s)/size)*5.7)
                for t in range(-width,width+1):
                    px,py=int(x+ax*s-ay*t),int(y+ay*s+ax*t)
                    if 0<=px<256 and 0<=py<256: pixels[py*256+px]=shade
    def chunk(kind,data):
        return struct.pack(">I",len(data))+kind+data+struct.pack(">I",zlib.crc32(kind+data))
    scan=b"".join(b"\0"+pixels[i:i+256] for i in range(0,len(pixels),256))
    path.write_bytes(b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",struct.pack(">IIBBBBB",256,256,8,0,0,0,0))
                     +chunk(b"IDAT",zlib.compress(scan))+chunk(b"IEND",b""))


def audio_assets():
    sounds=json.loads(zlib.decompress((ROOT/"SourceArt/models.json.z").read_bytes()))["sounds"]
    tasks=[]
    for name,pcm in sounds.items():
        path=tmp/("S_"+name+".wav")
        with wave.open(str(path),"wb") as wav:
            wav.setparams((1,2,22050,0,"NONE","not compressed"))
            wav.writeframes(base64.b64decode(pcm))
        task=u.AssetImportTask()
        task.filename=str(path)
        task.destination_path="/Game/Busan/Audio"
        task.automated=True
        task.replace_existing=True
        task.save=True
        tasks.append(task)
    ASSETS.import_asset_tasks(tasks)
    for name in sounds:
        if not LIB.does_asset_exist("/Game/Busan/Audio/S_"+name):
            raise RuntimeError("Sound import failed: "+name)
        if name in ("wind","rotors","engine"):
            sound=LIB.load_asset("/Game/Busan/Audio/S_"+name)
            sound.set_editor_property("looping",True)
            LIB.save_loaded_asset(sound,False)


for folder in ("Materials","Textures","Audio"):
    path = "/Game/Busan/" + folder
    if not LIB.does_directory_exist(path):
        LIB.make_directory(path)
tmp=ROOT/"Intermediate/BusanImport"
tmp.mkdir(parents=True,exist_ok=True)
shutil.copyfile(ROOT.parent/"native/map/surface.bin",tmp/"Surface.png")
textures={"Surface":import_texture(tmp/"Surface.png","Surface","mask")}
textures["ShopSigns"]=import_texture(ROOT/"SourceArt/ShopSigns.png","ShopSigns","mask")
falls=import_texture(ROOT/"SourceArt/CitizenFalls.png","CitizenFalls","color")
falls.set_editor_property("compression_settings",u.TextureCompressionSettings.TC_VECTOR_DISPLACEMENTMAP)
falls.set_editor_property("srgb",False)
falls.set_editor_property("mip_gen_settings",u.TextureMipGenSettings.TMGS_NO_MIPMAPS)
falls.set_editor_property("never_stream",True)
LIB.save_loaded_asset(falls,False)
textures["CitizenFalls"]=falls
for label,stem in (("Day","kloofendal_48d_partly_cloudy_puresky"),("Dusk","qwantani_sunset_puresky")):
    sky=import_texture(ART/(stem+".exr"),label+"Sky","color")
    sky.set_editor_property("srgb",False)
    sky.set_editor_property("max_texture_size",2048)
    LIB.save_loaded_asset(sky,False)
    textures[label]=sky
leaf_mask(tmp/"LeafMask.png")
textures["LeafMask"]=import_texture(tmp/"LeafMask.png","LeafMask","mask")
import_texture(ROOT.parent/"native/map/atlas.png","Atlas","color")
import_texture(ART/"gwangalli.png","Title","color")
wordmark=import_texture(ROOT/"SourceArt/Wordmark.png","Wordmark","color")
wordmark.set_editor_property("compression_settings",u.TextureCompressionSettings.TC_EDITOR_ICON)
wordmark.set_editor_property("lod_group",u.TextureGroup.TEXTUREGROUP_UI)
LIB.save_loaded_asset(wordmark,False)
for base,stem in (("Concrete","concrete_wall_007"),("Asphalt","asphalt_02"),("Sand","sand_01")):
    for suffix,kind,ext in (("","color","_diff.jpg"),("N","normal","_nor_gl.jpg")):
        textures[base+suffix]=import_texture(ART/(stem+ext),base+suffix,kind)
facade()
ground()
other_surfaces()
coastal_sky()
audio_assets()
u.log("Busan materials ready")
