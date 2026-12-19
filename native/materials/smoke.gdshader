shader_type spatial;
render_mode unshaded,depth_draw_never,cull_disabled,shadows_disabled;
uniform sampler2D grain : repeat_enable,filter_linear_mipmap;
varying flat vec4 state;
void vertex() {
	state=INSTANCE_CUSTOM;
	float size=length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX*mat4(INV_VIEW_MATRIX[0],INV_VIEW_MATRIX[1],INV_VIEW_MATRIX[2],MODEL_MATRIX[3]);
	VERTEX.xy*=size;
}
void fragment(){
	float t=state.x;
	vec2 uv=UV-.5;
	float a=state.y*6.28+t*1.54;
	vec2 q=mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)))*uv;
	float n=texture(grain,q*.275+vec2(state.y,t*.119)).r;
	n+=texture(grain,q*.87+state.y-t*.043).r*.42;
	n+=texture(grain,q*2.45+state.y).r*.13;
	float f=length(uv)*2.-.79*(n-.764);
	float alpha=(1.-smoothstep(.32,.93,f))*(1.-t*t)*(1.-smoothstep(.88,1.,length(uv)*2.));
	float heat=state.z*max(0.,1.-t*1.87);
	float core=heat*(1.26-smoothstep(.3,1.,f)*.84)*smoothstep(.56,1.03,n)*1.33;
	vec3 smoke=mix(vec3(.023,.022,.027),vec3(.28,.251,.217),smoothstep(.36,1.15,n-uv.y*.38));
	smoke*=.69+.25*state.y+.19*(1.-t);
	if(state.w>.5) smoke=vec3(.75,.89,1.1)*n;
	vec3 glow=vec3(4.9,.73,.046)*pow(core,2.)+vec3(.29,.22,.11)*pow(core,6.);
	ALBEDO=smoke+glow;
	ALPHA=alpha*min(1.,.74+heat)*smoothstep(.8,4.,-VERTEX.z);
}
