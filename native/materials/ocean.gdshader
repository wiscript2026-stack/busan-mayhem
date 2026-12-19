shader_type spatial;
render_mode specular_schlick_ggx;

uniform sampler2D ripple : repeat_enable, filter_linear_mipmap;
uniform sampler2D cover : repeat_disable, filter_linear_mipmap;
uniform sampler2D mirror : source_color, repeat_disable, filter_linear;
uniform bool reflect_city=false;
uniform float night=0.;
uniform float clock=0.;
varying vec3 world;

void vertex(){
	world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	float nearby=1.-smoothstep(190.,530.,length(CAMERA_POSITION_WORLD.xz-world.xz));
	VERTEX.y+=nearby*(.105*sin(world.x*.24+world.z*.55+clock*1.8)+.068*sin(world.x*.63-world.z*.25+clock*1.58));
}

void fragment() {
	float t=clock;
	vec2 p=world.xz;
	vec3 eye=normalize(CAMERA_POSITION_WORLD-world);
	float d=length(CAMERA_POSITION_WORLD-world);
	vec2 uv=p/vec2(5600.,4300.)+.5;
	float depth=clamp((190.-texture(cover,uv).a*255.)/1.6,0.,118.);
	if (max(abs(uv.x-.5),abs(uv.y-.5))>.496)depth=118.;
	float chop=texture(ripple,p*vec2(.021,.064)+t*vec2(.019,.009)).r;
	float swell=texture(ripple,p.yx*vec2(.027,.013)-t*vec2(.008,.012)).r;
	float slow=texture(ripple,p*.0038+t*.0031).r;
	float ruffle=texture(ripple,p*vec2(.113,.27)-t*vec2(.027,.061)).r;
	vec2 waves=vec2(chop+swell-1.,chop-swell)*.204+(slow-.5)*.11;
	waves+=vec2(ruffle-.5,.5-ruffle)*.117;
	float horizon=smoothstep(85.,1400.,d);
	waves*=mix(1.,.67,horizon);
	vec3 wave_normal=normalize(vec3(waves.x,1.,waves.y));
	NORMAL=normalize(mat3(VIEW_MATRIX)*wave_normal);

	float sandy=smoothstep(.002,.078,textureLod(cover,uv,5.).b);
	float front=depth+2.94*(swell-.5)+.8*chop;
	float breaker=sin(.69*front+t*1.21+slow*2.7);
	float froth=smoothstep(.82,1.46,breaker*.67+.75*ruffle+.56*chop);
	float foam=(1.-smoothstep(5.,23.,depth))*(.088+.912*sandy)*froth;
	float shallow=(1.-smoothstep(1.,69.,depth))*(.22+.78*sandy);
	vec3 sea=mix(vec3(.003,.041,.061),vec3(.022,.162,.159),shallow);
	sea*=.77+.38*slow+.095*swell;
	vec3 city=vec3(0.);
	float reflected=0.;
	if (reflect_city) {
		vec2 sample_uv=vec2(SCREEN_UV.x,1.-SCREEN_UV.y);
		vec2 tilt=vec2(dot(wave_normal.xz,INV_VIEW_MATRIX[0].xz),dot(eye.xz,wave_normal.xz));
		tilt*=vec2(.165,1.18)*(.8+.6*(1.-horizon));
		sample_uv+=tilt;
		float edge=smoothstep(.0,.037,min(min(sample_uv.x,1.-sample_uv.x),min(sample_uv.y,1.-sample_uv.y)));
		float fresnel=pow(1.-clamp(eye.y,0.,1.),2.);
		float weight=(.12+.7*fresnel)*edge*(1.-foam);
		vec4 image=texture(mirror,clamp(sample_uv,vec2(.002),vec2(.998)));
		vec4 blur=texture(mirror,clamp(sample_uv+vec2(.0016,.014*(swell-.5)),vec2(.002),vec2(.998)));
		image=mix(image,blur,.46);
		reflected=image.a*weight;
		city=image.rgb*weight*(.37+.21*night*night)*(.42+1.21*chop);
	}
	ALBEDO=mix(sea*(1.-reflected*.62),vec3(.76,.91,.89),foam);
	ROUGHNESS=.147+.075*horizon+.45*foam;
	METALLIC=.065;
	SPECULAR=.54*(1.-reflected*.8);
	EMISSION=city+vec3(.0,.022,.023)*shallow*(1.-night);
}
