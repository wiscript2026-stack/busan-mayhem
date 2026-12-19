shader_type spatial;
render_mode blend_add,unshaded,cull_disabled,depth_draw_never,shadows_disabled;
varying float tail;
void vertex(){
	tail=.5-VERTEX.y;
	VERTEX.x+=.03*tail*sin(TIME*38.+tail*12.);
}
void fragment(){
	float core=1.-smoothstep(.0,1.,tail);
	float pulse=.93+.07*sin(TIME*47.-tail*18.);
	vec3 tint=mix(vec3(.02,.21,1.),vec3(.14,.93,1.),core);
	ALBEDO=(tint+pow(core,6.)*vec3(.92,1.,1.))*1.52;
	ALPHA=core*pulse;
}
