shader_type spatial;
render_mode cull_disabled;

varying float panel;
varying float radius;
void vertex() {
	float phase=UV.x*10.;
	float t=length(VERTEX.xz)*2.;
	float crease=1.-cos(phase*6.2831853);
	VERTEX.y+=.111*sin(3.14159265*t)-.026*t*crease;
	if (t>.99) VERTEX.y-=.058*crease;
	panel=phase;
	radius=t;
}
void fragment() {
	float stripe=step(.5,fract(.5*panel));
	float hem=smoothstep(.91,.923,radius);
	float rib=1.-smoothstep(.018,.038,min(fract(panel),1.-fract(panel)));
	vec3 cloth=mix(COLOR.rgb,vec3(.86,.818,.733),stripe*.84);
	ALBEDO=mix(cloth,vec3(.77,.739,.682),max(hem,rib*.75));
	if (!FRONT_FACING) {
		NORMAL=-NORMAL;
		ALBEDO*=.56;
	}
	ROUGHNESS=.93;
	BACKLIGHT=cloth*.115;
}
