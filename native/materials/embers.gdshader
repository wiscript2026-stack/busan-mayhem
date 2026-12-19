shader_type spatial;
render_mode shadows_disabled;

uniform float clock=0.;
varying flat float glow;
varying flat float debris;
void vertex() {
	vec3 velocity=INSTANCE_CUSTOM.xyz;
	float seed=fract(dot(velocity,vec3(.324,.452,.243)));
	debris=step(.76,seed);
	float t=max(0.,clock-INSTANCE_CUSTOM.w);
	float age=t/(.58+1.79*seed);
	glow=(1.-debris)*(1.-smoothstep(.04,.97,age));
	vec3 v=velocity*exp(-1.36*t)-vec3(0.,23.*t,0.);
	vec3 along=normalize(v);
	vec3 side=normalize(cross(along,vec3(0.,1.,0.)));
	vec3 up=cross(along,side);
	float size=mix(.026+.062*seed,.28+.58*fract(41.*seed),debris);
	vec3 tip=velocity*(1.-exp(-1.36*t))/1.36-vec3(0.,11.5*t*t,0.);
	float span=mix(.19+length(v)*.038,size*1.7,debris);
	mat3 spin=mat3(side,up,along);
	vec3 offset=spin*(VERTEX*vec3(size,size*.69,span));
	VERTEX=tip+offset*(1.-smoothstep(.58,1.,age));
	NORMAL=spin*NORMAL;
}
void fragment() {
	ALBEDO=mix(vec3(.226,.058,.009),vec3(.091,.085,.078),debris);
	EMISSION=vec3(5.6,1.44,.156)*glow*glow;
	ROUGHNESS=.91;
}
