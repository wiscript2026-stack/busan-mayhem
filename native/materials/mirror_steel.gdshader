shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;
uniform bool lit=false;
uniform float night=0.;
void fragment(){
	ALBEDO=COLOR.rgb*(lit?.44+night:.34*(1.-night)+.012);
}
