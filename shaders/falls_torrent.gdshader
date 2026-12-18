shader_type spatial;
render_mode unshaded, cull_disabled;
#include "res://shaders/falls_torrent.gdshaderinc"

// x is span in metres. y measures *flight time* in seconds past the lip.
// The moving texture then stretches naturally with the falling water.
varying vec2 parcel;
varying vec3 world;
varying vec3 outward;
varying float bulge;

void vertex() {
	float t = zs_flow_time;
	float age = UV.y;
	float x = UV.x;
	float wear = smoothstep(-1.8,1.9,age);
	float start = smoothstep(-3.7,-0.6,age);
	float skew = 0.135*sin(0.61*x)+0.05*cos(x*1.42);
	parcel = vec2(x,age-t+skew);
	float heave = fall_noise(parcel*vec2(0.18,3.38));
	float fold = fall_noise(parcel*vec2(0.39,6.3)+heave*1.3);
	float rumple = fall_noise(parcel*vec2(1.36,6.4)+vec2(t*0.17,heave));
	bulge = heave*0.55+fold*0.31+rumple*0.14;
	// Rolled lobes travel out on the topside, then project in front of
	// the fall as the normal bends over. Keep their tips irregular.
	float amp = start*mix(0.85,4.8,wear)*(broad ? 1.0 : 0.66);
	amp *= 1.0-0.76*UV2.y;
	float crest = smoothstep(0.35,0.81,bulge);
	VERTEX += NORMAL*amp*(bulge-0.44+0.44*crest);
	VERTEX.x += (0.29*sin(UV.x*0.78+t*1.4+age)+0.43*(fold-0.5))*wear;
	world = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	outward = mat3(MODEL_MATRIX)*NORMAL;
}

void fragment() {
	float t = zs_flow_time;
	float age = UV.y;
	float aeration = smoothstep(-0.4,2.9,age);
	float start = smoothstep(-3.2,-0.4,age);
	float hit = smoothstep(2.98,3.82,age);
	// Fragments shear at the edges of each faster-moving tongue.
	vec2 p = parcel;
	float bend = fall_noise(p*vec2(0.45,2.78));
	p.x += 0.9*(bend-0.5) + 0.24*sin(2.1*p.x + age*3.6);
	p.y += 0.09*(fall_noise(p*vec2(1.06,3.54))-0.5);
	float cell = fall_noise(p*vec2(0.85,4.46)+bend);
	float stream = fall_noise(p*vec2(2.0,2.5)+cell*0.42);
	float detail = texture(grain,p*vec2(0.18,1.23)).r;
	float fizz = texture(grain,p*vec2(0.49,4.62)+vec2(t*0.09,-t*0.25)).r;
	float bubbles = texture(grain,p*vec2(1.22,10.6)+detail*0.10).r;
	// Crests whiten first. Leave translucent jade windows in the heavy
	// upper sheet. The thin eastern chute fans into longer pale threads.
	// The lip stretches a parcel vertically as it falls. Smaller
	// entrained eddies roll across the stretched sheets.
	vec2 roll = vec2(UV.x, (age-t)*16.0);
	vec2 curl = vec2(fall_noise(roll * 0.31),fall_noise(roll * 0.24 + 7.1));
	roll += 1.94*(curl-0.5) + vec2(0.38*sin(2.0*age+UV.x),0.58*cell);
	float tuft = fall_noise(roll * vec2(1.09,0.85));
	float lace = fall_noise(roll*2.22 + tuft*1.7);
	float spray = fall_noise(roll*4.71 + lace);
	float boil = 0.24*curl.x + 0.31*tuft + 0.27*lace + 0.18*spray;
	float churn = bulge*0.22+cell*0.11+stream*0.08+detail*0.06+fizz*0.05+boil*0.48;
	churn += 0.105*(UV2.x-0.95)+0.07*(bubbles-0.5);
	float froth = smoothstep(0.396,0.589,churn+0.057*aeration+0.026*hit);
	froth *= 0.31+0.69*start;

	// Bias geometric normals toward the overall arc so the shaded side
	// reads in blue while individual ridges still catch the key light.
	vec3 n = normalize(outward);
	vec3 face = normalize(cross(dFdx(world),dFdy(world)));
	if (dot(face,n)<0.0) face = -face;
	n = normalize(n+1.16*face);
	vec3 light = fall_light(n);
	float sun = clamp(dot(n,zs_key_direction),0.0,1.0);
	float ridge = smoothstep(0.31,0.77,bulge+0.26*(cell-0.5));
	float scatter = clamp(0.34+0.37*ridge+0.28*fizz-0.31*UV2.y,0.0,1.0);
	vec3 river = mix(vec3(0.06,0.24,0.235),vec3(0.25,0.72,0.61),scatter);
	river = mix(vec3(0.035,0.265,0.25),river,start);
	vec3 water = mix(river,vec3(0.24,0.41,0.62),aeration*0.9);
	vec3 snow = mix(vec3(0.21,0.39,0.64),vec3(1.14,1.20,1.23),
		clamp(0.07+0.30*ridge+0.18*sun+0.07*detail+0.48*boil,0.0,1.0));
	float shadow = 1.0-0.40*UV2.y;
	if (!broad) shadow *= 0.22+0.56*smoothstep(26.0,44.0,UV.x);
	if (broad) shadow *= 1.0-0.23*smoothstep(-14.0,1.0,UV.x);
	float rib_light = smoothstep(0.28,0.71,0.69*bulge + 0.31*cell);
	shadow *= 0.69 + 0.32 * rib_light;
	ALBEDO = mix(water,snow,froth)*vec3(0.86,1.025,1.21)*light*shadow*(0.62+0.14*bubbles+0.30*tuft+0.21*lace+0.17*spray);
}
