shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// A negative third channel selects a simulated pose instead of the gait cycle.
uniform sampler2D pose_map : filter_nearest, repeat_disable;
// Move vertices and normals together, including in the shadow pass.
const vec3 clothes[14] = {
	vec3(.056,.19,.32), vec3(.71,.174,.08), vec3(.72,.75,.7),
	vec3(.049,.324,.266), vec3(.031,.045,.065), vec3(.79,.413,.058),
	vec3(.39,.071,.082), vec3(.31,.46,.61), vec3(.29,.22,.414),
	vec3(.762,.358,.32), vec3(.17,.235,.105), vec3(.138,.168,.203),
	vec3(.565,.421,.241), vec3(.873,.786,.602)
};

void hinge(inout vec3 p, inout vec3 n, vec3 anchor, float a) {
	mat2 r = mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)));
	p.yz = anchor.yz + r*(p.yz-anchor.yz);
	n.yz = r*n.yz;
}

void vertex() {
	float phase = INSTANCE_CUSTOM.x;
	float pace = INSTANCE_CUSTOM.y;
	float run = max(0.,pace-1.);
	float walk = min(1.,pace);
	float swing = sin(phase);
	float side = sign(UV.x);
	float limb = abs(UV.x);
	float lift = max(0.,side*cos(phase));
	if (UV.y > .5) COLOR.rgb *= clothes[clamp(int(INSTANCE_CUSTOM.w+.1),0,13)];
	if (INSTANCE_CUSTOM.z < -.5) {
		int joint = limb < .5 ? 0 : (limb > 5.5 ? 1 : 1+int(limb+.1)+(side>0.?5:0));
		ivec2 uv = ivec2(3*joint, int(-INSTANCE_CUSTOM.z-.5));
		vec4 x = texelFetch(pose_map, uv, 0);
		vec4 y = texelFetch(pose_map, uv+ivec2(1,0), 0);
		vec4 z = texelFetch(pose_map, uv+ivec2(2,0), 0);
		VERTEX.x *= INSTANCE_CUSTOM.x;
		vec4 p = vec4(VERTEX,1.);
		VERTEX = vec3(dot(x,p),dot(y,p),dot(z,p));
		NORMAL = vec3(dot(x.xyz,NORMAL),dot(y.xyz,NORMAL),dot(z.xyz,NORMAL));
	} else if (limb > .5 && limb < 3.5) {
		float thigh = (.407+.326*run)*swing*side*walk + lift*.24*walk;
		float knee = -(.102+lift*(.64+.52*run))*walk;
		if (limb > 2.5) hinge(VERTEX,NORMAL,vec3(0,.113,0),-(thigh+knee)*.75);
		if (limb > 1.5) hinge(VERTEX,NORMAL,vec3(0,.477,-.012),knee);
		hinge(VERTEX,NORMAL,vec3(0,.875,0),thigh);
	} else {
		if (limb > 3.5 && limb < 5.5) {
			bool phone = INSTANCE_CUSTOM.z > .5 && INSTANCE_CUSTOM.z < 1.5 && side > 0.;
			float talking = INSTANCE_CUSTOM.z>1.5 ? .54+.32*sin(phase*5.2+side*1.8)+.13*cos(phase*8.3) : 0.;
			if (limb > 4.5) hinge(VERTEX,NORMAL,vec3(0,1.024,0),phone ? 2.34 : .14+walk*.21+run*.79+talking*1.15);
			hinge(VERTEX,NORMAL,vec3(0,1.319,0),phone ? 1.77 : -.106-(.35+.51*run)*swing*walk*side-.21*run+talking*.55);
			if (phone) VERTEX.x -= .081*smoothstep(1.25,1.55,VERTEX.y);
			float a = side*(.067+.06*walk);
			mat2 r = mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)));
			vec2 joint = vec2(.215*side,1.319);
			VERTEX.xy = joint + r*(VERTEX.xy-joint);
			NORMAL.xy = r*NORMAL.xy;
		}
		if (limb > 5.5) hinge(VERTEX,NORMAL,vec3(0,1.42,0),.12*run+.024*sin(phase*.5));
		hinge(VERTEX,NORMAL,vec3(0,.875,0),-.047*walk-.253*run+.014*cos(phase*2.));
	}
	if (INSTANCE_CUSTOM.z >= 0.) VERTEX.y += walk*((.044+.079*run)*swing*swing-.038)+.004*sin(phase*.53);
}

void fragment() {
	ALBEDO=COLOR.rgb;
	ROUGHNESS=.77;
	SPECULAR=.29;
	EMISSION=COLOR.rgb*.047;
}
