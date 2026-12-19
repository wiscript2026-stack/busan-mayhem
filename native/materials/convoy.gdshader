shader_type spatial;

uniform bool military = false;
uniform float wreck = 0.;
uniform float hit = 0.;
uniform float clock = 0.;
varying flat int finish;
varying vec3 local;

void vertex() {
	finish=int(UV.x+.1);
	local=VERTEX;
}
void fragment() {
	vec3 paint=COLOR.rgb;
	METALLIC=.28;
	ROUGHNESS=military ? .67 : .32;
	if (finish==0 && military) {
		float v=local.x*3.+local.y*4.+local.z*2.;
		float patch=sin(v+1.6*sin(local.z*4.+local.x*2.))+.42*sin(v*3.4+local.y*6.1);
		paint=mix(paint,vec3(.045,.053,.032),smoothstep(.64,.69,patch));
		paint=mix(paint,vec3(.226,.188,.106),smoothstep(.85,.92,-patch));
	}
	if (finish==1) {
		paint=vec3(.017,.042,.067);
		ROUGHNESS=.14;
		METALLIC=.58;
	} else if (finish==2 || finish==3) {
		paint=vec3(.013,.016,.021);
		ROUGHNESS=.9;
		METALLIC=.04;
	} else if (finish==4) {
		paint=vec3(.44,.47,.49);
		METALLIC=.81;
	} else if (finish>=6) {
		float pulse=step(.5,fract(clock*3.8));
		float power=finish==9 ? pulse*5. : (finish==10 ? (1.-pulse)*5. : 1.1);
		EMISSION=paint*power*(1.-wreck);
	}
	ALBEDO=mix(paint,vec3(.026,.022,.019)*(.84+.16*sin(local.y*17.)),wreck);
	EMISSION+=vec3(1.,.24,.05)*hit;
	ROUGHNESS=mix(ROUGHNESS,.96,wreck);
}
