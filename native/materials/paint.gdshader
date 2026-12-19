shader_type spatial;

uniform sampler2D tarmac : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 p;
void vertex() {
	VERTEX.y*=.08;
	p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
void fragment() {
	float rock=texture(tarmac,p.xz/8.75).r;
	float scuff=texture(tarmac,p.zx/2.1).r;
	float wear=smoothstep(.036,.18,rock*.84+scuff*.33);
	ALBEDO=mix(vec3(.096,.091,.081),COLOR.rgb*(.51+rock*.37+scuff*.37),wear);
	ROUGHNESS=.64+.16*wear;
}
