shader_type spatial;
// Riveted steel plating for a code-built hull (scripts/ships/battleship_model.gd).
// The hull's own frame is the drawing board: strakes of `plate.y` m run
// fore and aft, each butt-jointed every `plate.x` m and staggered a half plate
// from the strake below; the joins are dark lines, rivets dot each side of a
// seam, alternate strakes catch the light a touch differently (in-and-out
// plating) and a row of scuttles runs along `scuttles` (y, from z, to z).
// All of it fades out with distance, so far off it is plain paint.
render_mode cull_disabled;

uniform vec3 paint : source_color = vec3(0.07, 0.07, 0.075);
uniform float roughness_v = 0.55;
uniform float metallic_v = 0.25;
uniform vec2 plate = vec2(6.4, 1.35);
uniform float seam_dark = 0.45;
uniform vec4 scuttles = vec4(2.6, -44.0, 40.0, 3.2);
uniform float scuttle_on = 1.0;
uniform float grime = 0.25;

varying vec3 obj;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	obj = VERTEX;
}

float line_at(float v, float w) {
	float d = min(fract(v), 1.0 - fract(v));
	float aa = fwidth(v) * 1.2 + 1e-4;
	return 1.0 - smoothstep(w, w + aa, d);
}

void fragment() {
	vec3 c = paint;
	float far = smoothstep(60.0, 260.0, length(VERTEX));
	float strake = obj.y / plate.y;
	float row = floor(strake);
	float along = obj.z / plate.x + 0.5 * mod(row, 2.0);
	// In-and-out strakes and a little patchiness per plate.
	float p = hash(vec2(row, floor(along)));
	c *= mix(1.0, 0.9 + 0.2 * p, 1.0 - far);
	c *= mix(1.0, (mod(row, 2.0) < 1.0) ? 1.06 : 0.95, 1.0 - far);
	float seam = max(line_at(strake, 0.012), line_at(along, 0.004));
	// Rivets: dots in a row just over and under each strake seam, and up each butt.
	float fy = fract(strake) * plate.y;
	float rz = fract(obj.z / 0.32) - 0.5;
	float near_y = min(abs(fy - 0.09), abs(fy - (plate.y - 0.09)));
	float riv = 1.0 - smoothstep(0.035, 0.06, length(vec2(rz * 0.32, near_y)));
	float fz = fract(along) * plate.x;
	float rv = fract(obj.y / 0.32) - 0.5;
	float near_z = min(abs(fz - 0.09), abs(fz - (plate.x - 0.09)));
	riv = max(riv, 1.0 - smoothstep(0.035, 0.06, length(vec2(rv * 0.32, near_z))));
	riv *= 1.0 - smoothstep(30.0, 70.0, length(VERTEX));
	c *= 1.0 - seam_dark * seam * (1.0 - far);
	c += vec3(0.05) * riv;
	// Scuttles (portholes): dark glass with a brass rim.
	if (scuttle_on > 0.5 && obj.z > -scuttles.z && obj.z < -scuttles.y) {
		vec2 q = vec2(fract(obj.z / scuttles.w) - 0.5, (obj.y - scuttles.x) / scuttles.w);
		float r = length(q * vec2(scuttles.w, scuttles.w));
		float glass = 1.0 - smoothstep(0.17, 0.2, r);
		float rim = (1.0 - smoothstep(0.22, 0.25, r)) - glass;
		c = mix(c, vec3(0.62, 0.5, 0.25), rim * 0.8);
		c = mix(c, vec3(0.02, 0.025, 0.03), glass);
	}
	// Grime and rust weeping down from the seams and scuttles.
	float streak = hash(vec2(floor(obj.z * 2.3), 7.0));
	c = mix(c, c * vec3(1.05, 0.9, 0.8) + vec3(0.03, 0.012, 0.0), grime * streak * smoothstep(0.6, 0.0, fract(strake)) * (1.0 - far));
	ALBEDO = c;
	ROUGHNESS = roughness_v;
	METALLIC = metallic_v;
}
