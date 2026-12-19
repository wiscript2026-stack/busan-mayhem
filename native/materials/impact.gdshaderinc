// One short list of world-space hits per damaged building, shared by the
// walls, roofs, raised architectural trim and separate street-level glazing.
uniform sampler2D impact_marks : filter_nearest, repeat_disable;
varying flat vec2 impact_span;

float chip_hash(vec2 p) {
	vec3 a=fract(p.xyx*vec3(.1191,.1473,.1327));
	a+=dot(a,a.yzx+19.19);
	return fract((a.x+a.y)*a.z);
}

float chip_noise(vec2 p) {
	vec2 ij=floor(p);
	vec2 f=fract(p);
	f=f*f*(3.-2.*f);
	return mix(mix(chip_hash(ij),chip_hash(ij+vec2(1.,0.)),f.x),
			mix(chip_hash(ij+vec2(0.,1.)),chip_hash(ij+1.),f.x),f.y);
}

void impact_surface(vec3 world, vec3 n, float pane, bool roof_slab, float distance_to_eye, inout vec3 paint,
		inout vec3 glow, inout float rough, inout float metal) {
	// Resolve overlaps by proximity relative to the radius of the strike.
	float best=1.;
	vec2 uv=vec2(0.);
	float extent=0.;
	vec2 seed=vec2(0.);
	if (distance_to_eye>580.) return;
	for(int i=0; i<int(impact_span.y+.1); i++){
		int at=int(impact_span.x+.1)+i;
		vec4 mark=texelFetch(impact_marks,ivec2(at%256,at/256),0);
		vec3 delta=world-mark.xyz;
		float depth=dot(delta,n);
		float thickness=roof_slab ? 2.45 : min(1.4,abs(mark.w)*.47);
		if(abs(depth)>thickness) continue;
		vec3 flat_delta=delta-n*depth;
		float r2=dot(flat_delta,flat_delta)/(mark.w*mark.w);
		if(r2<best) {
			best=r2;
			uv=(abs(n.y)>.7 ? flat_delta.xz : vec2(dot(flat_delta,cross(n,vec3(0.,1.,0.))),flat_delta.y))/abs(mark.w);
			extent=mark.w;
			seed=fract(mark.xy*.17+mark.zy*.29);
		}
	}
	if(extent==0.) return;
	float r=sqrt(best);
	float grit=chip_noise(uv*91.+seed*5.);
	float medium=chip_noise(uv*23.+seed*4.);
	float coarse=chip_noise(uv*8.+seed*7.);
	float jag=r+.17*(medium-.5)+.11*(grit-.5)+.24*(coarse-.5);
	float pixel=clamp(.00083*distance_to_eye/abs(extent),.001,.048);
	float blur=max(pixel,.004);
	float fade=1.-smoothstep(.74,1.,r);
	float heavy=smoothstep(2.2,6.,abs(extent));
	// Irregular radial cracks, linked by offset arcs in the glass.
	float a=atan(uv.y,uv.x+.00001)*1.91+seed.x*7.+.14*medium+.11*coarse;
	float sector=floor(a);
	float spoke=abs(fract(a)-.5)*max(.09,r);
	float limit=chip_hash(vec2(sector,1.));
	float line_width=.002+limit*.004;
	float split=(1.-smoothstep(line_width,line_width+blur*1.8,spoke))*
		(1.-smoothstep(.47+limit*.47,.52+limit*.47,r));
	float arc=abs(fract((r+.023*medium+.048*coarse)*8.5+limit)-.5);
	float web=max(split,(1.-smoothstep(.015,.05+pixel*5.,arc))*step(.35,limit)*(1.-smoothstep(.32,.63,r)));
	float hard=float(extent>0. && extent<1.3);
	float missing=.26+.21*heavy;
	float broken=(1.-smoothstep(missing,missing+.021+blur,jag))*(1.-hard);
	float chip=1.-smoothstep(.01,.018+blur,abs(jag-missing-.01));
	float fracture=clamp(web*(1.-broken)+chip*.86,0.,1.)*fade*(1.-.84*hard);
	vec3 glass=mix(paint*vec3(.61,.74,.8),vec3(.006,.011,.014)*(.54+medium),broken);
	glass=mix(glass,vec3(.44,.61,.68),fracture*(.24+.65*grit));
	float glass_weight=max(max(broken,fracture),.39*fade);
	float soot=(1.-smoothstep(.15,.73,jag))*(.72+.23*medium);
	float pit=.11+.22*heavy+.14*hard;
	float spall=1.-smoothstep(pit,pit+.05+blur,jag);
	float border=1.-smoothstep(.012,.052+blur,abs(jag-pit-.06));
	vec3 masonry=mix(paint,vec3(.026,.022,.019),soot);
	masonry=mix(masonry,vec3(.35,.30,.25)*(.47+grit),border*.8);
	masonry=mix(masonry,vec3(.047,.041,.037)*(.25+grit*1.35),spall);
	masonry*=1.-.91*split*fade;
	float pressure=float(extent<0.);
	float scuff=max(max(split*fade,soot),max(spall,border))*(1.-.82*pressure);
	vec3 result=mix(mix(paint,masonry,1.-pressure*.82),mix(paint,glass,glass_weight),pane);
	// A heavy blast can expose bent reinforcement behind missing cladding.
	if(heavy>0. && extent>0.) {
		float hole=(1.-smoothstep(.19,.24+blur,jag))*heavy;
		vec2 rods=abs(fract(uv*abs(extent)*vec2(2.9,2.35)+.12*coarse)-.5);
		float bar=1.-smoothstep(.027,.047+pixel*5.,min(rods.x,rods.y));
		vec3 steel=vec3(.16,.086,.044)*(.55+grit);
		result=mix(result,mix(vec3(.009,.007,.006),steel,bar),hole);
	}
	float affected=mix(scuff,glass_weight,pane)*fade;
	paint=mix(paint,result,fade);
	glow=glow*(1.-affected)+pane*fracture*vec3(.034,.06,.07);
	rough=mix(rough,.93,affected);
	metal*=1.-affected;
}
