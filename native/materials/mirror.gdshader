shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;

uniform sampler2D cuts:filter_nearest,repeat_disable;
uniform float night=0.;
varying vec2 room;
varying flat float seed;
varying flat float shade;
varying float height;

void vertex() {
	int id=int(UV2.x+.1);
	vec2 cut=texelFetch(cuts,ivec2(id%256,id/256),0).rg;
	if (cut.y<0.) VERTEX=vec3(0.);
	else if (cut.y>0.) VERTEX.y=min(VERTEX.y,cut.x);
	room=UV;
	if (cut.y>0.) room.y*=cut.y;
	seed=fract(UV2.y);
	height=VERTEX.y;
	shade=.68+NORMAL.x*.26+NORMAL.z*.21;
}

void fragment() {
	vec3 q=fract((floor(room)+seed*211.).xyx*vec3(.1031,.109,.093));
	q+=dot(q,q.yzx+33.33);
	float window=fract((q.x+q.y)*q.z);
	vec3 colour=mix(vec3(.12,.172,.216),vec3(.36,.333,.31),seed);
	colour*=shade*(.61+.72*window)*smoothstep(-3.,32.,height)*.81+.036;
	vec3 lights=mix(vec3(.26,.52,.91),vec3(.91,.54,.23),step(.27,fract(window*19.+seed)));
	colour*=mix(vec3(1.),vec3(1.,.54,.31),smoothstep(.0,.33,night));
	ALBEDO=mix(colour,vec3(.008,.012,.025),night*night)+lights*step(.735,window)*night*night;
}
