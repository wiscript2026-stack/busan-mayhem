shader_type sky;

uniform sampler2D clouds : repeat_enable, filter_linear_mipmap;

float star_hash(vec3 p) {
	p=fract(p*vec3(.1031,.11369,.13787));
	p+=dot(p,p.yzx+19.19);
	return fract((p.x+p.y)*p.z);
}

void sky(){
	vec3 ray=EYEDIR;
	float alt=max(ray.y,0.);
	vec3 moon=normalize(vec3(-.816,.27,-.51));
	float d=length(ray-moon);
	float zenith=smoothstep(0.,.75,alt);
	vec3 sky_colour=mix(vec3(.035,.072,.164),vec3(.002,.006,.026),pow(zenith,.33));
	vec3 warm_glow=vec3(.108,.074,.085)*exp(-14.*alt);
	float haze=texture(clouds,ray.xz*.12/max(.09,alt+.08)).r;
	float mist=smoothstep(.38,.77,haze)*smoothstep(.035,.19,alt);
	vec3 stars=ray*130.;
	float star=smoothstep(.992,1.,star_hash(floor(stars)));
	star*=1.-smoothstep(.025,.22,length(fract(stars)-.5));
	sky_colour+=warm_glow+vec3(.09,.11,.17)*mist*.29;
	sky_colour+=vec3(.64,.75,1.)*star*(1.-.89*mist)*smoothstep(.04,.43,alt);
	float halo=.16*exp(-d*12.)+.55*exp(-d*54.);
	float spots=texture(clouds,ray.xy*14.).r;
	float disk=(1.-smoothstep(.014,.0165,d))*(1.65+spots*1.6);
	sky_colour+=vec3(.67,.81,1.)*(halo+disk)*(1.-.49*mist);
	COLOR=sky_colour;
}
