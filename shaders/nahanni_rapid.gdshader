shader_type spatial;
render_mode cull_disabled, unshaded, depth_draw_never;
#include "res://shaders/reference_globals.gdshaderinc"

#include "res://shaders/nahanni_surge.gdshaderinc"

uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform vec4 rocks[12];
uniform vec2 downstream = vec2(0.0,-1.0);
uniform float wave_scale = 1.0;
uniform bool shoal = false;
uniform bool valley = false;
varying vec3 world;
varying vec4 hydraulic;
varying vec2 drift;
varying vec3 wave_normal;
varying float lift;
varying vec2 tumble;

float bell(float d) { return exp(-d*d); }

void vertex() {
	float t = zs_flow_time;
	float x = UV.x;
	float s = UV.y;
	float edge = smoothstep(0.15,1.8,UV2.x)*smoothstep(0.0,0.6,UV2.y)
		*smoothstep(0.0,8.0,s)*(1.0-smoothstep(60.0,72.0,s));
	// Net current past each obstruction, a bow cushion on its upstream
	// face, and two diverging tongues of aerated water in its lee.
	float wake = 0.0;
	float pillow = 0.0;
	float shoal_flow = 0.0;
	float bend = 0.0;
	float breaker = 0.0;
	float lee = 0.0;
	vec2 slope = vec2(0.0,-0.15);
	for (int i=0; i<12; i++) {
		vec3 d = vec3(UV-rocks[i].xy,rocks[i].z);
		float r = d.z;
		float aft = max(0.0,d.y);
		if (shoal || valley) {
			// Each boulder stirs its own tongue in the wide plunge pool.
			vec2 scaled = vec2(d.x, (d.y-2.0)*0.64) / (r+5.8);
			shoal_flow = max(shoal_flow, 1.0-smoothstep(0.32,1.5,dot(scaled,scaled)));
		}
		float side = abs(d.x)-r*0.83-aft*0.20;
		float fan = smoothstep(-r,0.0,d.y)*exp(-aft*0.145);
		float surge = rapid_surge(rocks[i].y,t);
		float shoulder = bell((abs(d.x)-r*0.87)/0.86);
		float lip = d.y+r*0.48-0.48*surge-0.29*side;
		float impact = shoulder*bell(lip/0.74)*(0.28+0.68*surge);
		breaker += impact;
		vec2 lip_gradient = vec2(-0.29*sign(d.x),1.0);
		slope -= 1.66*impact*(lip*lip_gradient/0.5476+vec2(sign(d.x)*(abs(d.x)-r*0.87)/0.7396,0.0));
		lee += bell(d.x/(r*0.78))*bell((d.y-r*0.83)/1.6);
		wake += fan*(bell(side/0.78)+0.44*bell(d.x/r));
		float bow = d.y+r*0.76+0.16*abs(d.x);
		float cushion = 0.54*bell(bow/0.96)*bell(d.x/(r*1.24));
		pillow += cushion;
		slope -= 2.0*cushion*vec2(d.x/(r*r*1.5376),bow/0.9216);
		bend += d.x*bell(d.x/(1.6*r))*bell(d.y/3.8)*0.63;
	}
	// Steeper upstream faces, long turbulent backs. Water moves through
	// these trains while the main crests stay over the same bed features.
	if (shoal) edge *= shoal_flow;
	float q = x-bend;
	float chute = 0.5+0.5*sin(q*0.92+0.27*s+sin(s*0.53));
	// Offset the crest spacing over broad submerged ledges, leaving
	// quieter gaps between trains in the deeper tongues.
	float ledge = sin(0.48*s+1.35*sin(q*0.54))+0.63*sin(0.67*q-0.32*s);
	float phase = s*1.24 + ledge*1.24 + 1.18*sin(0.53*q+0.17*s) + 0.62*sin(q*1.22-s*0.42)
		+ 0.36*sin(2.7*t-s*1.6+q);
	float angle = phase+0.20*sin(phase);
	float profile = 0.5+0.5*cos(angle);
	float wave = pow(profile,1.45);
	// Differentiate the broad profile in stream coordinates. Interpolating
	// these slopes keeps lighting continuous across the mesh diagonals.
	vec2 gradient = vec2(0.0,1.24)
		+1.24*cos(0.48*s+1.35*sin(q*0.54))*vec2(0.729*cos(q*0.54),0.48)
		+0.7812*cos(0.67*q-0.32*s)*vec2(0.67,-0.32)
		+1.18*cos(0.53*q+0.17*s)*vec2(0.53,0.17)
		+0.62*cos(q*1.22-s*0.42)*vec2(1.22,-0.42)
		+0.36*cos(2.7*t-s*1.6+q)*vec2(1.0,-1.6);
	float boil = textureLod(grain,vec2(q,s-4.8*t)/13.0,1.9).r;
	float active_flow = (0.31+0.66*chute)*(0.76+0.29*smoothstep(-1.3,0.6,ledge))+0.52*min(wake,1.0);
	// Across a wide section the fast stream splits into tongues. Pin them
	// to the bed, with open lanes between the wakes of the large rocks.
	if (valley) {
		vec2 bar = vec2(q + 3.1*sin(s*0.19 + q*0.07),s + 0.38*q);
		float split = textureLod(grain,bar/vec2(34.0,48.0),2.0).r;
		float tongues = smoothstep(0.37,0.67,split);
		float current = max(shoal_flow,tongues);
		edge *= 0.12 + 0.88*current;
		active_flow *= 0.31 + 0.70*current;
	}
	// The bed holds the standing wave in place. Individual sections build
	// slowly, pitch forward, then shed a shorter roller into the trough.
	// Keep frequency independent of position to prevent shearing over time.
	float cycle = fract(0.63*t-0.087*s+0.10*sin(x*0.91+s*0.46)
		+0.075*sin(2.21*t+0.56*x-0.61*s)+0.04*sin(1.73*t-1.13*x));
	float build = smoothstep(0.0,0.43,cycle);
	float drop = smoothstep(0.41,0.69,cycle);
	float refill = smoothstep(0.68,1.0,cycle);
	float pitch = smoothstep(0.27,0.53,cycle)*(1.0-smoothstep(0.53,0.71,cycle));
	float strength = smoothstep(0.28,0.94,active_flow);
	float height = 1.0+strength*(0.23*build-0.68*drop+0.45*refill);
	float spill = smoothstep(0.27,0.98,wave)*active_flow;
	float travel = smoothstep(0.39,0.96,cycle);
	float front = angle-0.34-1.83*travel;
	float breaking = smoothstep(0.37,0.56,cycle)*(1.0-smoothstep(0.63,0.96,cycle));
	float band = breaking*strength*min(active_flow,1.0)*mix(0.40,1.0,drop);
	float roller = pow(0.5+0.5*cos(front),2.0)*band;
	float cap = wave*active_flow*height + pillow + wake*0.28 + breaker + 0.58*roller;
	float rise = 0.15+pillow+active_flow*(0.91*wave*height+0.22*boil)+wake*0.19;
	rise += (boil-0.5)*(0.09+0.31*cap);
	rise += breaker*(0.64+0.38*boil)+roller*(0.18+0.29*boil);
	float slope_wave = 0.66*active_flow*height*pow(profile,0.45)*sin(angle);
	float slope_roll = 0.325*band*(0.5+0.5*cos(front))*sin(front);
	slope -= gradient*((slope_wave+slope_roll)*(1.0+0.20*cos(phase)));
	// Foam persists after the water falls. Carry it past the new lip.
	float wash = drop*(1.0-refill)*strength*active_flow;
	tumble = vec2(roller,wash*(0.5+0.5*cos(front-0.56)));
	vec2 across = vec2(-downstream.y,downstream.x);
	vec2 normal_xz = -(across*slope.x+downstream*slope.y)*wave_scale;
	wave_normal = normalize(vec3(normal_xz.x,1.0,normal_xz.y));
	// Soften only the highest peaks where a lip meets a rock cushion.
	float excess = max(0.0,rise-1.42);
	lift = wave_scale*edge*(min(rise,1.42)+excess/(1.0+0.92*excess));
	VERTEX.y += lift;
	VERTEX.xz += downstream*wave_scale*edge*(spill*(0.12+0.19*pitch*strength)+0.08*roller+0.21*breaker);
	world = VERTEX;
	hydraulic = vec4(edge,cap,wake,lee);
	drift = vec2(q,s+0.44*sin(x*0.79+s*0.36));
}

void fragment() {
	float t = zs_flow_time;
	vec2 flow = drift-vec2(0.0,t*5.3);
	flow += vec2(0.13*sin(4.5*drift.x+drift.y-6.0*t),-0.48)*tumble.x;
	// Keep the long filaments in stream coordinates. On steep faces,
	// project finer froth across the height of the moving water.
	vec2 p = flow+0.16*(vec2(texture(grain,flow/7.5).r,texture(grain,flow/5.8+0.46).r)-0.5);
	float a = texture(grain,p/vec2(3.4,8.8)).r;
	float b = texture(grain,(p-vec2(0.0,0.81*t))/vec2(1.33,2.55)).r;
	vec3 normal = normalize(wave_normal);
	vec2 face = vec2(dot(world.xz,vec2(0.81,0.59))+t*2.9, lift-0.75*t);
	float steep = 1.0-smoothstep(0.42,0.91,normal.y);
	float c = mix(texture(grain,p/vec2(0.81,1.02)).r,texture(grain,face/0.91).r,steep);
	float bubbles = mix(texture(grain,p/0.26).r,texture(grain,face/0.23).r,steep);
	float crest = hydraulic.y;
	float wake = hydraulic.z;
	float froth = 0.70*crest+0.39*wake-0.21*hydraulic.w+0.56*tumble.y;
	float churn = 0.30*a+0.29*b+0.29*c+0.12*bubbles;
	// Broken rafts leave the cap and stretch into trails through the trough.
	float trail = texture(grain,(p+vec2(0.17*b,0.39*t))/vec2(1.26,6.9)).r;
	float lace = smoothstep(0.52,0.79,0.57*trail+0.25*c+0.18*bubbles);
	float foam = smoothstep(0.56,0.83,churn+0.37*min(froth,1.08)+0.12*(b-0.5));
	foam = max(foam,lace*(0.58+0.31*min(wake,1.0)));
	foam *= 0.52+0.48*smoothstep(0.18,0.62,0.54*c+0.46*bubbles);
	// At skimming distance, open moving windows in the thickest caps.
	// Keep a rim of tiny bubbles along each gap as the raft pulls apart.
	float range_to_eye = distance(world,CAMERA_POSITION_WORLD);
	float detail = 1.0-smoothstep(7.0,32.0,range_to_eye);
	vec2 cross_flow = vec2(-downstream.y,downstream.x);
	vec2 sheet = vec2(dot(world.xz,cross_flow),dot(world.xz,downstream)-5.3*t)+0.24*(vec2(b,c)-0.5);
	float raft = texture(grain,sheet/vec2(3.7,4.9)).r;
	float coverage = 0.63*raft+0.21*c+0.16*bubbles;
	float gaps = 1.0-smoothstep(0.32,0.58,coverage);
	float rim = smoothstep(0.30,0.42,coverage)*(1.0-smoothstep(0.42,0.52,coverage));
	float openings = detail*gaps*(1.0-0.52*rim*smoothstep(0.42,0.66,bubbles));
	foam *= 1.0-0.94*openings;
	normal.xz += vec2(b-0.5,c-0.5)*(0.37+0.46*tumble.x);
	normal = normalize(normal);
	vec3 eye = normalize(CAMERA_POSITION_WORLD-world);
	float fres = pow(1.0-clamp(dot(eye,normal),0.0,1.0),3.0);
	vec3 sky = zs_hemi_sky*zs_hemi_energy/PI;
	vec3 light = sky*1.35 + zs_key_irradiance/PI*(0.39+0.61*max(0.0,dot(normal,zs_key_direction)));
	// Dark channels with a band of light transmitted through thin lips.
	float thin = smoothstep(0.42,1.58,lift);
	float scatter = clamp(0.19*crest+0.22*wake+0.48*thin+0.33*(a-0.5),0.0,1.0);
	vec3 body = mix(vec3(0.015,0.087,0.083),vec3(0.095,0.44,0.32),scatter);
	body *= 1.0-0.51*openings;
	vec3 water = body*light+sky*(0.045+0.37*fres);
	water += vec3(0.018,0.135,0.085)*thin*zs_key_irradiance/PI;
	water += zs_key_irradiance*pow(max(0.0,dot(reflect(-eye,normal),zs_key_direction)),140.0)*0.32;
	vec3 white = vec3(0.83,0.94,0.98)*light*(0.19+0.28*b+0.32*c+0.34*bubbles);
	float shade = 1.0-0.29*clamp(hydraulic.w,0.0,1.0);
	if (shoal) {
		water *= vec3(0.94,1.06,1.30);
		white *= vec3(0.85,0.99,1.10);
	}
	if (valley) {
		water = water*vec3(0.89,1.36,1.75) + light*vec3(0.042,0.138,0.184);
		white *= vec3(0.87,1.0,1.14);
		foam = max(foam*0.96, smoothstep(0.51,0.77,trail + 0.36*wake)*0.49);
	}
	ALBEDO = mix(water,white,foam)*shade;
	ALPHA = hydraulic.x * (0.78+0.22*smoothstep(0.45,0.84,foam)) * (1.0-smoothstep(300.0,750.0,range_to_eye));
}
