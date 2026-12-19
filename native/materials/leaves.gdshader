shader_type spatial;
render_mode cull_disabled;
uniform sampler2D leaf:repeat_disable,filter_linear_mipmap;
varying vec3 shade;
varying vec3 world;
void vertex() {
	world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	shade=COLOR.rgb;
	VERTEX.x+=.008*sin(world.x*1.3+world.z+TIME*1.64);
	shade*=.81+.38*VERTEX.y;
}
void fragment(){
	float foliage=texture(leaf,UV).r;
	float fade=smoothstep(25.,160.,length(CAMERA_POSITION_WORLD-world));
	if(foliage<mix(.355,.112,fade)) discard;
	vec3 colour=shade*(.17+1.14*foliage)*vec3(.76,.73,.56);
	ALBEDO=colour;
	ROUGHNESS=.92;
	BACKLIGHT=vec3(.092,.122,.033);
	NORMAL=normalize(NORMAL+mat3(VIEW_MATRIX)*vec3(0.,.59,0.));
}
