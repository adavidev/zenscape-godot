shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

global uniform float zs_daylight;
uniform int species;
uniform float body_length;
uniform vec3 dye : source_color;
uniform vec3 trim : source_color;
uniform bool ribbon = false;

// Delayed gusts carry the same bend into the fins. Limit displacement
// through the tunnel, then let the loose ends sweep farther out.
varying float fold;
varying vec3 view_pos;
void vertex() {
	float t = max(-VERTEX.z / body_length, 0.0);
	float clock = TIME + 2.1*float(species);
	float gust = 0.78+0.22*sin(1.6*clock-4.0*t);
	float phase = 7.4*t*body_length/68.0-3.7*clock+0.42*sin(2.5*t-clock);
	float free_end = smoothstep(0.0,1.0,t)+2.6*max(t-1.0,0.0);
	vec2 bend = vec2(3.5*sin(phase),1.55*cos(phase*1.37));
	float a = atan(VERTEX.x,VERTEX.y);
	float flutter = 2.4*phase+0.9*sin(a*3.0+phase);
	fold = 0.58*sin(flutter+4.0*a)+0.42*sin(3.7*phase-7.0*a);
	float puff = smoothstep(0.0,0.32,t)*gust;
	VERTEX.xy += normalize(VERTEX.xy)*puff*(1.05*fold+0.46*sin(phase*2.0));
	VERTEX.xy += free_end*gust*bend;
	if (ribbon) {
		float ripple = phase*1.8 + 2.0*a + UV.x*1.6;
		VERTEX.xy += UV.y*gust*vec2(4.2*sin(ripple),5.1*cos(ripple+phase*0.4));
		VERTEX.z += 1.4*UV.y*sin(ripple);
		fold = sin(ripple);
	}
	view_pos = (MODELVIEW_MATRIX*vec4(VERTEX,1.0)).xyz;
}

float line_at(float d, float width) {
	return 1.0-smoothstep(width,width+clamp(fwidth(d),0.001,0.06),abs(d));
}

void fragment() {
	// Follow the displaced folds on both sides of the cloth.
	vec3 face = normalize(cross(dFdx(view_pos),dFdy(view_pos)));
	NORMAL = normalize(mix(NORMAL,face*sign(dot(face,NORMAL)),0.72));
	float u = min(UV.x,1.0-UV.x);
	float t = UV.y;
	vec3 ivory = vec3(1.0,0.81,0.49);
	vec3 ink = vec3(0.009,0.019,0.045);
	vec3 cloth = dye;
	if (ribbon) {
		float band = abs(UV.x-0.5) + 0.065*sin(t*9.0);
		cloth = mix(dye, ivory, smoothstep(0.24,0.26,band));
		cloth = mix(cloth,trim,line_at(band-0.44,0.025));
	} else {
		// Staggered scallops wrap continuously across the dorsal seam.
		float face_t = t*body_length/68.0;
		float row = t*18.0;
		float x = fract(UV.x*16.0 + 0.5*floor(row))-0.5;
		float y = fract(row);
		float arc = sqrt(max(0.0,0.31-x*x));
		float scales = line_at(y-arc-0.18,0.026);
		cloth *= 0.78+0.22*y;
		if (species == 1) {
			cloth = mix(cloth,ivory,smoothstep(0.18,0.37,u));
			cloth = mix(cloth,trim,1.0-smoothstep(0.025,0.07,abs(u-0.23)));
			vec2 cell = vec2(UV.x*24.0,t*29.0);
			float h = fract(sin(dot(floor(cell),vec2(13.1,71.7)))*4271.3);
			float spot = length(fract(cell)-0.5+0.2*sin(vec2(h*32.0,h*15.0)));
			cloth = mix(cloth,ink,(1.0-smoothstep(0.09,0.16,spot))*step(0.27,h)*step(u,0.33));
		} else {
			cloth = mix(cloth,trim,scales*smoothstep(0.14,0.2,face_t));
			cloth = mix(cloth,ivory,smoothstep(0.39,0.46,u));
		}
		cloth = mix(cloth,trim,line_at(face_t-0.16-0.035*sin(u*TAU),0.007));
		// Painted eyes sit on the flared shoulder, visible on approach.
		vec2 eye = vec2((u-0.151)*26.0,(face_t-0.073)*15.5);
		float r = length(eye);
		cloth = mix(cloth,ink,1.0-smoothstep(1.02,1.05,r));
		cloth = mix(cloth,ivory,1.0-smoothstep(0.92,0.95,r));
		cloth = mix(cloth,vec3(1.0,0.47,0.035),1.0-smoothstep(0.73,0.76,r));
		cloth = mix(cloth,ink,1.0-smoothstep(0.54,0.57,length(eye+vec2(0.0,0.14))));
		cloth = mix(cloth,vec3(1.0),1.0-smoothstep(0.12,0.15,length(eye+vec2(0.21,0.32))));
		cloth = mix(cloth,ivory,step(face_t,0.018)+step(0.989,t));
		vec2 seams = abs(fract(UV*vec2(16.0,18.0)+0.5)-0.5);
		float edge = min(seams.x,seams.y);
		cloth *= 1.0-0.34*line_at(edge,0.011);
		float fine = 1.0-smoothstep(0.009,0.04,fwidth(row));
		float thread = step(0.34,fract((seams.x<seams.y ? row : u*16.0)*17.0));
		cloth = mix(cloth,ivory,0.45*thread*fine*line_at(edge-0.018,0.003));
	}
	float wave = sin(UV.x*TAU*16.0+sin(t*24.0))*sin(t*45.0);
	// Slightly mismatched panels, like the balloon's dyed gores.
	vec2 panel = floor(UV*vec2(16.0,18.0));
	float patch = fract(sin(dot(panel,vec2(37.0,11.0)))*4382.0);
	cloth *= 0.82+0.17*patch+0.045*wave+0.11*fold;
	if (!FRONT_FACING && !ribbon) {
		cloth = mix(cloth,dye,0.36);
	}
	ALBEDO = cloth;
	ROUGHNESS = 0.95;
	float transmission = (!FRONT_FACING && !ribbon) ? 0.51+0.10*wave+0.12*fold : 0.36;
	EMISSION = cloth * transmission * (0.46+0.54*zs_daylight);
}
