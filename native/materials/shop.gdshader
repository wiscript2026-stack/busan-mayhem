shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://materials/impact.gdshaderinc"
uniform sampler2D cuts : filter_nearest, repeat_disable;
uniform float night = 0.;
varying vec3 p;
varying vec2 local;
varying flat vec3 across;
varying flat float front;
varying flat float seed;

void vertex() {
	int id=int(INSTANCE_CUSTOM.x+.1);
	impact_span=texelFetch(cuts,ivec2(id%256,id/256),0).ba;
	p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	vec3 dx=MODEL_MATRIX[0].xyz;
	across=normalize(dx);
	local=vec2(VERTEX.x*length(dx),VERTEX.y*length(MODEL_MATRIX[1].xyz));
	front=NORMAL.z;
	seed=fract(abs(MODEL_MATRIX[3].x*.241+MODEL_MATRIX[3].z*.127));
}

float line(float x,float w) {
	return 1.-smoothstep(w,w+.018,abs(x));
}

void fragment() {
	ALBEDO=vec3(.036,.043,.051);
	METALLIC=.22;
	ROUGHNESS=.34;
	if (front>.5) {
		vec3 eye=normalize(CAMERA_POSITION_WORLD-p);
		float facing=max(.12,dot(eye,cross(across,vec3(0.,1.,0.))));
		vec2 slope=vec2(-dot(eye,across),-eye.y)/facing;
		vec2 panel=vec2(2.8,1.49);
		vec2 uv=vec2(mod(local.x+2.8,5.6)-2.8,local.y);
		vec2 hit=(sign(slope)*panel-uv)/(slope+vec2(.00001));
		float t=min(3.9,min(hit.x,hit.y));
		vec2 back=uv+slope*t;
		float wood=.34+.38*smoothstep(.03,.19,fract(back.x*4.))+.14*sin(back.x*32.);
		vec3 interior=mix(vec3(.17,.096,.061),vec3(.125,.155,.158),seed)*wood;
		float ceil_strip=0.;
		if (back.y>1.45) {
			ceil_strip=line(abs(back.x)-1.52,.28)*line(t-1.75,.10);
			interior=vec3(.14,.13,.095)*(.64+.21*sin(t*16.));
		} else if (back.y< -1.46) {
			vec2 tiles=abs(fract(vec2(back.x,t)*1.66)-.5);
			interior=vec3(.136,.121,.114)*(.91-.48*smoothstep(.46,.5,max(tiles.x,tiles.y)));
		} else if (abs(back.x)<2.77) {
			float shelf=line(fract(back.y*2.)-.5,.064)*step(back.y,.97);
			vec3 stock=mix(COLOR.rgb,vec3(.58,.345,.174),fract(floor(back.x*5.)*.62+floor(back.y*2.)*.16));
			interior+=stock*.33*step(.23,fract(back.x*5.))*step(.6,fract(back.y*2.))*step(back.y,.86);
			interior+=shelf*vec3(.39,.246,.136);
		}
		vec2 front_uv=uv+slope*.96;
		float lamp=line(abs(front_uv.x)-1.41,.15)*line(front_uv.y-.8,.079)*step(.96,t);
		float flex=line(abs(front_uv.x)-1.41,.012)*step(.83,front_uv.y)*step(.96,t);
		interior*=1.-flex;
		float counter=step(front_uv.y,-.51)*step(.96,t);
		interior=mix(interior,vec3(.071,.036,.019)*(.62+.34*sin(front_uv.x*47.)),counter);
		interior+=line(front_uv.y+.51,.046)*vec3(.37,.23,.14)*step(.96,t);
		float fade=1.-smoothstep(44.,115.,length(CAMERA_POSITION_WORLD-p));
		float film=line(local.y+.39,.027)+line(local.y+.29,.012);
		vec3 inside=mix(vec3(.065,.04,.021),interior,fade);
		ALBEDO=vec3(.012,.026,.032)+inside*.41+film*.32;
		float power=.51+night*1.87;
		EMISSION=inside*power+vec3(1.,.63,.26)*(lamp+ceil_strip)*power*2.36*fade;
		METALLIC=.29;
		ROUGHNESS=.152;
		SPECULAR=.64;
		if(impact_span.y>.5) impact_surface(p,normalize(cross(across,vec3(0.,1.,0.))),1.,false,length(CAMERA_POSITION_WORLD-p),ALBEDO,EMISSION,ROUGHNESS,METALLIC);
	}
}
