shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
varying flat int finish;
void vertex(){
	finish=int(UV.x+.1);
}
void fragment(){
	vec3 cloth=COLOR.rgb;
	ALBEDO=cloth;
	METALLIC=.4;
	ROUGHNESS=.35;
	if (finish==0) {
		ROUGHNESS=.79;
		METALLIC=.035;
	} else if (finish==2) {
		ROUGHNESS=.162;
		METALLIC=.76;
	} else if (finish==3) {
		EMISSION=cloth*3.45;
	} else if (finish==4) {
		EMISSION=cloth*.148;
		METALLIC=.25;
	}
	// Edge light keeps the silhouette legible over the water after dark.
	float rim=pow(1.-max(dot(NORMAL,VIEW),0.),3.);
	EMISSION+=vec3(.043,.078,.119)*rim+cloth*.046;
}
