shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://materials/impact.gdshaderinc"

// Each box keeps its parent lot ID. Use the same cut as the original facade,
// including in the shadow pass. A sliced vertical pier ends at the new roof.
uniform sampler2D cuts : filter_nearest, repeat_disable;
uniform float night = 0.;
varying flat vec3 finish;
varying vec3 p;

void vertex() {
	int id = int(INSTANCE_CUSTOM.x + .1);
	vec4 state = texelFetch(cuts, ivec2(id % 256, id / 256), 0);
	vec2 cut=state.rg;
	impact_span=state.ba;
	float h = MODEL_MATRIX[1].y;
	float cap = cut.x - MODEL_MATRIX[3].y;
	if (cut.y < 0. || (cut.y > 0. && cap <= -.5*h)) {
		VERTEX = vec3(0.);
	} else if (cut.y > 0.) {
		VERTEX.y = min(VERTEX.y, cap/h);
	}
	p = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	finish = INSTANCE_CUSTOM.yzw;
}

void fragment() {
	float seed = finish.z;
	int kind = int(finish.x + .1);
	vec3 colour = mix(vec3(.30,.294,.25),vec3(.58,.602,.611),seed);
	float metal = .04;
	if (kind == 1) {
		colour = mix(vec3(.24,.27,.31),vec3(.47,.51,.53),seed);
		metal = .57;
	} else if (kind == 2) {
		colour = vec3(.064,.074,.082);
		metal = .4;
	} else if (kind == 3) {
		colour = vec3(.24,.139,.087);
		metal = .41;
	} else if (kind == 4) {
		colour = vec3(.45,.466,.432);
	} else if (kind == 5) {
		float ribs = sin((p.y+dot(p.xz,vec2(.4,.36)))*112.);
		float ring = smoothstep(.37,.45,length(UV-.5));
		colour = vec3(.046,.055,.062)*(.9+.42*ribs+ring);
		metal = .35;
	} else if (kind >= 6) {
		colour = vec3(.44,.5,.54);
		vec3 led = mix(vec3(.18,.61,1.),vec3(1.,.71,.39),smoothstep(.47,.67,seed));
		EMISSION = night*night*(kind==7 ? vec3(4.,.04,.012) : led*1.84)*finish.y;
	}
	ALBEDO = colour*finish.y;
	METALLIC = metal;
	ROUGHNESS = .72-.68*metal;
	if(impact_span.y>.5) impact_surface(p,normalize(mat3(INV_VIEW_MATRIX)*NORMAL),0.,false,length(CAMERA_POSITION_WORLD-p),ALBEDO,EMISSION,ROUGHNESS,METALLIC);
}
