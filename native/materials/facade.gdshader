shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://materials/impact.gdshaderinc"

uniform float night = 0.;
uniform sampler2D concrete : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform sampler2D cuts : filter_nearest, repeat_disable;
uniform sampler2D profiles : filter_nearest, repeat_disable;

varying vec3 pos;
varying vec2 room;
varying flat float style;
varying flat float roof;
varying flat vec3 profile;
varying flat vec2 damage;

float hash21(vec2 p) {
	vec3 p3=fract(vec3(p.xyx)*vec3(.1031,.103,.0973));
	p3+=dot(p3,p3.yzx+33.33);
	return fract((p3.x+p3.y)*p3.z);
}

float seam(float coord, float w, float aa) {
	return 1.-smoothstep(w-aa,w+aa,abs(coord));
}

void vertex() {
	int id=int(UV2.x+.1);
	ivec2 key=ivec2(id%256,id/256);
	vec4 state=texelFetch(cuts,key,0);
	damage=state.rg;
	impact_span=state.ba;
	vec4 info=texelFetch(profiles,key,0);
	profile=info.xyz;
	style=UV2.y;
	roof=abs(NORMAL.y);
	room=UV;
	if (damage.y<0. || (damage.y>0. && style>=3. && info.w<3.)) {
		VERTEX=vec3(0.);
	} else if (damage.y>0.) {
		VERTEX.y=min(VERTEX.y,damage.x);
		room.y*=damage.y;
	}
	pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}

// Intersect a view ray with the side, floor, ceiling or back of a single
// recessed room. Curtains sit at a shallower depth than the back wall.
vec3 interior(vec2 uv, vec2 slope, float rnd, vec2 aa) {
	vec2 sides=(step(vec2(0.),slope)-uv)/(slope+vec2(.00001));
	float t=max(0.,min(.78,min(sides.x,sides.y)));
	vec2 at=clamp(uv+slope*t,vec2(0.),vec2(1.));
	float ceiling=step(.999,at.y);
	float back=step(.779,t);
	float side=1.-step(.001,min(at.x,1.-at.x));
	float light=.18+.21*side+.54*back+.72*ceiling;
	light*=.61+.39*smoothstep(.02,.4,min(at.y,1.-at.y)+.34*ceiling);
	float lamp=ceiling*seam(at.x-.5,.18,aa.x)*seam(t-.36,.063,aa.y);
	float picture=back*seam(at.x-.48,.23,aa.x)*seam(at.y-.52,.21,aa.y);
	float chair=step(at.y,.28+.12*rnd)*step(.42,at.x);
	vec2 front=uv+slope*min(.071,t);
	float curtain=(1.-smoothstep(.0,.033,min(front.x,1.-front.x)-.05-.24*rnd))*step(.42,rnd);
	float drape=.74+.21*cos(front.x*95.)*(1.-smoothstep(.011,.06,aa.x));
	float shade=step(.54,rnd)*smoothstep(1.1-rnd*.72,1.13-rnd*.72,front.y);
	float slats=.84+.16*sin(front.y*174.)*(1.-smoothstep(.006,.05,aa.y));
	light*=1.-.61*picture-.51*chair;
	light=mix(light,drape,curtain);
	light=mix(light,slats,shade);
	return vec3(light, max(curtain,shade),lamp*(1.-shade));
}

void fragment() {
	float seed=fract(style);
	bool tower=style>=1. && style<2.;
	bool apt=style<1.;
	bool retail=style>=2. && style<3.;
	float dist=length(CAMERA_POSITION_WORLD-pos);
	float near_detail=1.-smoothstep(65.,187.,dist);
	float relative_height=profile.y>0. ? clamp((pos.y-profile.x)/profile.y,0.,1.) : .54;
	bool tall=tower && profile.y>65.;
	float stain=texture(grain,pos.xz*.012+pos.yy*vec2(.0016,.007)).r;
	float burn=(damage.y>0.) ? 1.-smoothstep(.32,4.4,damage.x-pos.y+stain*1.22) : 0.;
	ROUGHNESS=.86;
	METALLIC=0.;
	EMISSION=vec3(0.);
	float window_mask=0.;
	if (roof>.5) {
		float dirt=texture(concrete,pos.xz*.158).r;
		vec2 panel=abs(fract(pos.xz*vec2(.34,.17))-.5);
		float seamline=smoothstep(.479,.5,max(panel.x,panel.y))*(1.-smoothstep(66.,230.,dist));
		vec3 tar=mix(vec3(.084,.141,.124),vec3(.198,.254,.22),seed);
		vec3 cement=mix(vec3(.143,.157,.159),vec3(.342,.342,.32),seed);
		vec3 surface=mix(cement,tar,float(seed<.35 && !tower));
		surface*=.32+1.36*dirt+.56*stain-.19*seamline;
		ALBEDO=mix(surface,vec3(.067,.052,.044)*(.6+dirt),burn);
	} else {
		vec2 cell=floor(room);
		vec3 nv=normalize(mat3(INV_VIEW_MATRIX)*NORMAL);
		// Separate adjacent panels around curved towers and successive street corners.
		float face_index=floor(dot(nv.xz,vec2(77.4,133.6)));
		vec2 local=fract(room);
		vec2 edge=.5-abs(local-.5);
		vec2 pixel=fwidth(room);
		vec2 aa=clamp(pixel*.57,vec2(.001),vec2(.22));
		float rnd=hash21(cell+seed*161.+vec2(face_index,0.));
		float col=hash21(vec2(cell.x+face_index,seed));
		float row=hash21(vec2(cell.y,seed*55.));
		float fine=1.-smoothstep(.25,1.18,length(pixel));
		vec3 eye=normalize(CAMERA_POSITION_WORLD-pos);
		vec3 across=cross(nv,vec3(0.,1.,0.));
		float facing=clamp(dot(eye,nv),.035,1.);
		vec2 plane=vec2(dot(across,pos),pos.y);
		float dirt=texture(concrete,plane*.167).r;
		vec3 wall=mix(vec3(.262,.257,.231),vec3(.49,.497,.472),seed);
		if (retail && seed<.38) wall=mix(vec3(.184,.078,.048),vec3(.38,.292,.185),seed*2.6);
		if (style>=3.) wall=vec3(.169,.164,.157);
		if (tower) wall=mix(vec3(.061,.077,.097),vec3(.192,.209,.22),seed);
		vec2 cladding=plane*(retail && seed<.38 ? vec2(3.,9.) : vec2(.88,1.68));
		cladding.x+=.5*mod(floor(cladding.y),2.);
		vec2 tiles=abs(fract(cladding)-.5);
		float grout=smoothstep(.47,.5,max(tiles.x,tiles.y));
		wall*=.42+1.27*dirt+.29*stain+near_detail*(.086*hash21(floor(cladding))-.22*grout);
		vec2 trim=tower ? vec2(.026,.081) : (apt ? vec2(.088,.165) : vec2(.059,.113));
		if (apt && col>.83) trim.x=.28;
		if (retail && room.y<1.) trim=vec2(.048,.061);
		if (style>=3.) trim=vec2(.91);
		vec2 opening=smoothstep(trim-aa,trim+aa,edge);
		vec2 lip=smoothstep(trim-aa-.026,trim+aa-.026,edge);
		float mid=seam(local.x-.5,tower?.013:.021,aa.x);
		float bar=seam(local.y-(tower?.247:(apt?.328:.737)),.018,aa.y);
		float pane=opening.x*opening.y*(1.-mid)*(1.-bar);
		float frame=clamp(lip.x*lip.y-pane,0.,1.);
		float under=1.-smoothstep(.01,.17,1.-local.y);
		vec3 alloy=mix(vec3(.057,.061,.063),vec3(.207,.23,.24),seed);
		wall*=1.-.24*under*fine;
		if (tall) {
			float belt=step(mod(cell.y,12.),.1);
			wall*=.75+col*.25+.35*belt;
			pane*=1.-.38*belt;
		}
		vec3 body=mix(wall,alloy,frame);
		vec2 slope=-vec2(dot(eye,across)*1.53,eye.y)/facing;
		vec3 room_light=vec3(.54,.14,0.);
		if (near_detail>.0) {
			room_light=mix(room_light,interior(local,slope,rnd,aa),near_detail);
		}
		vec3 ray=reflect(-eye,nv);
		float fres=pow(1.-facing,3.);
		float sky=smoothstep(-.12,.24,ray.y+(.5-rnd)*.048);
		float cloud=texture(grain,ray.xz*.17/(.26+abs(ray.y))+.029*relative_height).r;
		float tower_hue=fract(seed*4.31);
		vec3 tint=tower ? mix(vec3(.042,.105,.149),vec3(.082,.142,.144),tower_hue) : vec3(.041,.067,.078);
		float glint=.38+.34*col+.23*row+.48*rnd;
		vec3 glass=tint*(.33+sky*(.19+cloud))*(glint+.29*fres);
		glass+=vec3(.122,.115,.098)*room_light.x*(.12+room_light.y*.92);
		glass*=.68+.32*smoothstep(.016,.129,min(edge.x,edge.y));
		if (tall) {
			float spine=smoothstep(.77,.82,col);
			glass*=mix(.53,1.6,relative_height)*(.84+.45*tower_hue+.46*spine);
			float skyband=step(.957,relative_height)+.58*step(.74,relative_height)*step(relative_height,.755);
			glass+=vec3(.076,.103,.122)*skyband;
			EMISSION+=night*night*skyband*vec3(.091,.192,.26)*(1.-burn);
		}
		float ratio=tower ? .74 : (style>=3. ? 0. : (apt?.43:.56));
		float glass_mask=mix(ratio,pane,fine);
		window_mask=glass_mask;
		float base_ao=mix(.49,1.,smoothstep(-.12,2.6,room.y));
		float occlusion=mix(.68,1.,smoothstep(.005,.076,min(edge.x,edge.y)))*fine+1.-fine;
		float soil=burn*(.62+.33*stain);
		ALBEDO=mix(mix(body,glass,glass_mask)*base_ao*occlusion,vec3(.031,.026,.023),soil);
		ROUGHNESS=mix(.82,mix(.137,.24,rnd),glass_mask*(1.-soil));
		METALLIC=mix(.22*frame,tower?.49:.23,glass_mask)*(1.-soil);
		SPECULAR=mix(.32,.61,glass_mask);
		float lights=step(.884-.218*night,rnd)*step(.124,col);
		vec3 warmth=mix(vec3(.57,.794,1.),vec3(1.,.572,.248),step(.29,hash21(vec2(col,row))));
		float glow=(.46+.93*room_light.x+room_light.z*2.34)*(.33+.68*row);
		EMISSION+=warmth*lights*(.004+night*night*.95)*glass_mask*glow*(1.-burn);
	}
	if(impact_span.y>.5) impact_surface(pos,normalize(mat3(INV_VIEW_MATRIX)*NORMAL),window_mask,roof>.5,dist,ALBEDO,EMISSION,ROUGHNESS,METALLIC);
}
