shader_type spatial;
uniform float night = 0.0;
uniform float power = 1.0;
void fragment(){
	ALBEDO=COLOR.rgb;
	EMISSION=COLOR.rgb*(.16+4.15*night)*power;
	ROUGHNESS=.55;
}
