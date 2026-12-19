shader_type spatial;

uniform sampler2D cover : repeat_disable,filter_linear_mipmap_anisotropic;
uniform sampler2D paving : source_color,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D tarmac : source_color,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D sand : source_color,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D bumps : hint_normal,repeat_enable,filter_linear_mipmap;
uniform sampler2D dunes : hint_normal,repeat_enable,filter_linear_mipmap;
uniform sampler2D stone : hint_normal,repeat_enable,filter_linear_mipmap;
uniform sampler2D grain : repeat_enable,filter_linear_mipmap;
varying vec3 point;
void vertex(){point=VERTEX;}

float noise(vec2 p){
	vec3 t=fract(p.xyx*vec3(.1031,.11369,.13787));
	t+=dot(t,t.yzx+19.19);
	return fract((t.x+t.y)*t.z);
}
void fragment(){
	vec2 p=point.xz;
	float d=length(CAMERA_POSITION_WORLD-point);
	vec2 uv=p/vec2(5600.,4300.)+.5;
	vec4 field=texture(cover,uv);
	float mot=1.-step(.5,max(abs(uv.x-.5),abs(uv.y-.5)));
	float grass=max(smoothstep(.24,.78,field.g)*mot,smoothstep(24.,72.,point.y));
	float beach=field.b*mot;
	float width=clamp(fwidth(field.r)*.51,.023,.19);
	float road=smoothstep(.523-width,.523+width,field.r)*mot;
	float fine=texture(paving,p/5.).r;
	float weather=texture(grain,p/103.).r;
	float mottled=texture(grain,p/25.).r;
	float slow=texture(grain,p/870.).r;
	float scrub=texture(grain,p/232.+slow*.17).r;
	vec3 moss=mix(vec3(.019,.034,.026),vec3(.083,.109,.042),smoothstep(.21,.8,slow));
	moss*=.19+scrub*scrub*1.65+.51*weather+.15*mottled;
	// Running-bond pavement, with subpixel filtering for the mortar.
	vec2 grid=p*vec2(1.73,3.46);
	vec2 px=clamp(fwidth(grid)*.52,vec2(.004),vec2(.38));
	grid.x+=mod(floor(grid.y),2.)*.5;
	vec2 delta=fract(grid)-.5;
	vec2 seam=smoothstep(vec2(.485,.474)-px,vec2(.485,.474)+px,abs(delta));
	float visible=1.-smoothstep(12.,55.,d);
	float joint=max(seam.x,seam.y)*visible;
	float stone_id=noise(floor(grid));
	float var_tile=(stone_id-.5)*visible;
	float band=1.-smoothstep(.13,.17,abs(fract(grid.y/14.)-.5));
	vec3 base=mix(vec3(.191,.18,.161),vec3(.18,.185,.19),weather);
	base*=.57+fine*.92+weather*.29+var_tile*.31-.43*joint-.28*visible*band;
	vec3 paving_colour=mix(base,moss,grass);
	float swash=1.-smoothstep(-1.58,.06,point.y+mottled*.12);
	vec3 sand_colour=texture(sand,p/5.5).rgb*vec3(.83,.79,.73)*(.81+.25*weather+.19*scrub);
	sand_colour*=1.-swash*.49;
	paving_colour=mix(paving_colour,sand_colour,beach);
	// Break up repeated asphalt, darkening the cracks and kerbside dirt.
	vec3 stone_base=texture(tarmac,p/8.75).rgb;
	vec3 second=texture(tarmac,vec2(p.x+p.y,p.y-p.x)/23.).rgb;
	stone_base=mix(stone_base,second,.25+.28*smoothstep(.28,.66,weather));
	float edge=(1.-smoothstep(.54,.78,field.r))*mot;
	float strip=smoothstep(.35,.47,field.r)*(1.-smoothstep(.46,.61,field.r))*mot;
	float stain=.62+.39*weather+.31*mottled-.28*edge;
	vec3 street=stone_base*vec3(.419,.441,.469)*stain;
	paving_colour*=1.-strip*.36;
	ALBEDO=mix(paving_colour,street,road);
	vec2 tile_normal=texture(stone,p/5.).rg-.5;
	tile_normal+=sign(delta)*seam*(1.-seam)*visible*.54;
	vec2 detail=mix(tile_normal,texture(dunes,p/5.5).rg-.5,beach);
	detail=mix(detail,texture(bumps,p/8.75).rg-.5,road);
	detail+=vec2(weather-.5,mottled-.5)*grass*.78;
	NORMAL=normalize(NORMAL+mat3(VIEW_MATRIX)*vec3(detail.x,0.,detail.y)*.59);
	ROUGHNESS=clamp(.89-.22*road-.54*swash*beach+.14*(weather-.5)-.06*joint,.21,.98);
	SPECULAR=.29+.19*road;
}
