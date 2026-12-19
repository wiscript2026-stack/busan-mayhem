shader_type spatial;
uniform float night=0.;
varying flat int finish;
void vertex() {
	finish=int(UV.x+.1);
}
void fragment() {
	ALBEDO=COLOR.rgb;
	METALLIC=.39;
	ROUGHNESS=.254;
	if (finish==1) {
		ALBEDO=vec3(.017,.033,.048);
		ROUGHNESS=.116;
		METALLIC=.48;
	} else if (finish==2 || finish==3) {
		ALBEDO=vec3(.012,.013,.016);
		ROUGHNESS=finish==2?.92:.52;
		METALLIC=.03;
	} else if (finish==4 || finish==5) {
		ALBEDO=vec3(.63,.65,.65);
		METALLIC=finish==4?.81:.06;
	} else if (finish>=6) {
		vec3 lamp=finish==6 ? vec3(.93,.92,.81) : (finish==7 ? vec3(.76,.024,.009) : vec3(1.,.31,.017));
		ALBEDO=lamp*.48;
		EMISSION=lamp*(.42+night*(finish==6 ? 6.8 : 2.41));
	}
}
