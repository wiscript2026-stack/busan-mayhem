shader_type spatial;

uniform vec3 uniform_color : source_color;
uniform float phase;
uniform float stride;
uniform float elevation;
uniform float recoil;
uniform float hit;

void bend(inout vec3 p, inout vec3 n, float y, float a) {
	mat2 r=mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)));
	p.yz=r*(p.yz-vec2(y,0.))+vec2(y,0.);
	n.yz=r*n.yz;
}

void vertex() {
	if (UV.y>.5) COLOR.rgb*=uniform_color;
	float side=sign(UV.x);
	float limb=abs(UV.x);
	float lift=max(0.,side*cos(phase));
	if (limb>.5 && limb<3.5) {
		float thigh=stride*(.69*sin(phase)*side+lift*.24);
		float knee=-stride*(.09+lift*1.13);
		if (limb>2.5) bend(VERTEX,NORMAL,.113,-(thigh+knee)*.75);
		if (limb>1.5) bend(VERTEX,NORMAL,.477,knee);
		bend(VERTEX,NORMAL,.875,thigh);
	} else {
		if (limb>3.5 && limb<5.5) {
			VERTEX.x-=side*.186*(1.-smoothstep(.68,1.29,VERTEX.y));
			if (limb>4.5) bend(VERTEX,NORMAL,1.024,1.08);
			bend(VERTEX,NORMAL,1.319,.98);
		}
		if (limb>3.5) {
			float tilt=limb>5.5 && limb<6.5 ? elevation*.63 : elevation+recoil*.14;
			bend(VERTEX,NORMAL,1.319,tilt);
		}
		bend(VERTEX,NORMAL,.875,-.14*stride+.09*hit);
	}
	VERTEX.y+=stride*(.093*sin(phase)*sin(phase)-.028)+.005*sin(phase*.64);
}

void fragment() {
	ALBEDO=COLOR.rgb;
	ROUGHNESS=.79;
	EMISSION=COLOR.rgb*.06+vec3(.68,.15,.05)*hit;
}
