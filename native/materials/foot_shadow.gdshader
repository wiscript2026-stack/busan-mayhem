shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;
void fragment() {
	ALBEDO = vec3(.015,.012,.01);
	ALPHA = .42*(1.-smoothstep(.07,.5,distance(UV,vec2(.5))));
}
