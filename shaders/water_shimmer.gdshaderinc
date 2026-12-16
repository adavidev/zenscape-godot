uniform float water_shimmer : hint_range(0.0, 1.0) = 1.0;

// Fine capillary waves cross the broader swell. Filter their slopes with
// the texture's mip chain before using them to break up the mirror.
vec2 zs_capillary(sampler2D tex, vec2 p, vec2 drift, float t, vec2 dx, vec2 dy) {
	vec2 stretch = vec2(0.54, 1.32);
	vec2 a = textureGrad(tex, (p - drift*t)*stretch, dx*stretch, dy*stretch).xy - 0.5;
	vec2 b = textureGrad(tex, (p.yx + vec2(-0.085,0.061) * t) * 1.68, dx.yx * 1.68, dy.yx * 1.68).yx - 0.5;
	return a * vec2(0.36,0.62) + b * 0.37;
}

// A short crest flashes as it rolls through the reflection angle. Keep
// the footprint in world space, and soften it before it falls below a pixel.
float zs_crest_flash(vec2 p, vec2 along, vec2 tilt, float t, float pixel, float span) {
	float fp = pixel / span;
	if (fp > 0.42) return 0.0;
	vec2 uv = p / span;
	vec3 h = fract(floor(uv).xyx * vec3(0.1031,0.11369,0.13787));
	h += dot(h,h.yzx + 19.19);
	h = fract((h.xxy+h.yzz)*h.zyx);
	float phase = t * (2.5 + h.y * 3.7) + h.x * 6.28318;
	float roll = sin(phase);
	vec2 local = fract(uv)-0.5 - (h.yz-0.5)*0.52 - along * (0.052 * roll);
	vec2 q = vec2(dot(local,vec2(along.y,-along.x)),dot(local,along));
	q.y += q.x*(h.x-0.5)*0.51;
	q += vec2(dot(tilt,vec2(along.y,-along.x)),dot(tilt,along))*0.47;
	vec2 extent = vec2(0.077 + 0.119*h.z,0.042);
	vec2 width = sqrt(extent*extent + vec2(0.13,0.31)*fp*fp);
	vec2 lens = q / width;
	float area = extent.x*extent.y / (width.x*width.y);
	return exp2(-dot(lens,lens)*1.9) * area * smoothstep(0.44,0.98,roll) * (1.0-smoothstep(0.16,0.42,fp));
}

float zs_water_shimmer(vec2 p, vec3 eye, vec3 n, vec3 sun, float t, float fp) {
	float alignment = dot(reflect(-eye,n),sun);
	if (alignment < 0.58 || sun.y < -0.03) return 0.0;
	vec2 along = length(sun.xz) > 0.001 ? normalize(sun.xz) : vec2(0.0,1.0);
	float lobe = exp2(-16.0 * (1.0-alignment));
	float fleck = zs_crest_flash(p-8.1,along,n.xz,t*1.2,fp,0.058);
	float fine = zs_crest_flash(p,along,n.xz,t,fp,0.155);
	float mid = zs_crest_flash(p+13.7,along,n.xz,t*0.81,fp,0.64);
	float far_glint = zs_crest_flash(p-3.1,along,n.xz,t*0.67,fp,2.85);
	return lobe * (fleck*4.2 + fine*5.9 + mid*6.4*smoothstep(0.002,0.019,fp)
		+ far_glint*6.5*smoothstep(0.025,0.13,fp));
}

// Both the broad reflection and the flashes have to follow the same light.
// Fade out at moonset, and leave the warm daytime response unchanged.
vec4 zs_water_path(vec3 eye, vec3 smooth_n, vec3 facet, float breakup, float share,
		out vec3 source, out float sparkle_gain, out bool lunar) {
	vec3 sun = zs_sun_direction;
	vec3 moon = zs_moon_direction;
	float day = smoothstep(-0.03, 0.12, sun.y);
	lunar = day <= 0.01; // Same threshold as zs_lake_glint.
	source = lunar ? moon : sun;
	sparkle_gain = day;
	vec4 path = zs_lake_glint(reflect(-eye, smooth_n), sun, moon, zs_celestial_clear, 0.0, share);
	if (lunar) {
		path.rgb = vec3(0.70, 0.83, 1.0);
		// The shared glint already includes lunar phase.
		float rise = smoothstep(0.0, 0.14, moon.y) * zs_night;
		path.a *= 2.45 * rise;
		sparkle_gain = 0.78 * rise * (0.5 - 0.5 * dot(moon, sun));
	}
	float hit = dot(reflect(-eye, facet), source);
	path.a *= mix(1.0, smoothstep(0.99, 0.998, hit) * 1.6, breakup);
	return path;
}
