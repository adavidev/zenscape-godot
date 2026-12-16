shader_type spatial;
render_mode diffuse_lambert_wrap,cull_disabled;
varying vec3 local;
void vertex(){ local = VERTEX; }
void fragment(){
	vec3 q = local * vec3(95.,305.,330.);
	q.yz += .41*q.x;
	vec3 f = floor(q);
	float grain = fract(sin(dot(f,vec3(35.2,73.6,10.4)))*438.53)-.5;
	float fade = 1.0-smoothstep(.55,2.0,length(fwidth(q)));
	ALBEDO = COLOR.rgb*(1.0+.30*grain*fade);
	ROUGHNESS = .91;
	BACKLIGHT = COLOR.rgb*.32;
	EMISSION = COLOR.rgb*.105;
}
