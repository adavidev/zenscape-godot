shader_type sky;
// The cloud march runs in the half-resolution pass (half_res_clouds).
render_mode use_half_res_pass;
// March in the final pass: intermediate sky passes also receive native fog.
#include "res://shaders/reference_cloud_march.gdshaderinc"
#define ZS_NIGHT_LIGHTS_APART
#include "res://shaders/reference_sky_common.gdshaderinc"
#include "res://shaders/reference_display.gdshaderinc"
#include "res://shaders/sky_ridges.gdshaderinc"
#define ZS_CLOUD_SEA_SHADE
#include "res://shaders/sky_cloud_sea.gdshaderinc"
#include "res://shaders/night_sky.gdshaderinc"

        
        
        
        
        
        
        
#include "res://shaders/flight_night.gdshaderinc"
        float lunar_crater(vec2 p, vec2 center, float radius, float blur) {
          float rim = length(p - center) / radius - 1.0;
          float edge = 0.22 + blur / radius;
          float relief = exp(-rim * rim / (edge * edge)) - 0.8 * (1.0 - smoothstep(-0.6, 0.0, rim));
          return relief * (1.0 - smoothstep(0.25, 1.0, blur / radius));
        }

        // Broad basalt plains with irregular edges. The smaller crater rims
        // fade with the angular footprint so they hold up in a banked turn.
        float lunar_surface(vec2 p, float blur) {
          vec3 q = vec3(p, 0.73);
          float coast = zs_night_fbm(q * 5.2, 4, blur * 5.2);
          float west = length((p - vec2(-0.39, 0.24)) * vec2(0.84, 1.05)) - 0.40;
          float east = length((p - vec2(0.29, 0.14)) * vec2(1.0, 1.18)) - 0.27;
          float north = length(p - vec2(0.09, 0.50)) - 0.18;
          float basin = min(min(west, east), min(north, length(p - vec2(0.62, 0.35)) - 0.105));
          float sea = 1.0 - smoothstep(-0.07, 0.06, basin + (coast - 0.5) * 0.94);
          float grain = zs_night_fbm(q * 13.0, 4, blur * 13.0);
          float rock = 0.88 - sea * 0.26 + (coast - 0.5) * 0.32 + (grain - 0.5) * 0.52;
          vec2 surface = p + (grain - 0.5) * vec2(0.028, -0.023);
          float relief = lunar_crater(surface, vec2(-0.21, -0.57), 0.089, blur)
            + lunar_crater(surface, vec2(0.49, -0.34), 0.052, blur)
            + lunar_crater(surface, vec2(-0.44, 0.09), 0.063, blur)
            + lunar_crater(surface, vec2(-0.58, -0.36), 0.036, blur)
            + lunar_crater(surface, vec2(0.56, 0.45), 0.043, blur);
          rock += relief * 0.135;
          return clamp(rock, 0.39, 1.0);
        }

        // Same galactic plane as SkyObjects. A broken dust lane crosses
        // cold outer wisps and a denser, warmer knot of starlight.
        vec3 flight_galaxy(vec3 room, float pixel) {
          vec3 pole = normalize(vec3(0.6, 0.25, 0.75));
          float d = dot(room, pole);
          if (abs(d) > 0.54) return vec3(0.0);
          float core = smoothstep(-0.45, 0.94, dot(room, normalize(cross(pole, vec3(0.0,1.0,0.0)))));
          vec3 p = room + pole * d * 1.65;
          float warp = zs_night_noise(p * 3.2) * 0.08;
          float width = mix(0.116, 0.195, core);
          float x = (d + warp) / width;
          float band = exp(-x*x);
          float glow = zs_night_fbm(p * 6.0, 5, pixel * 11.0);
          float knots = zs_night_fbm(p * 28.0 + 7.3, 4, pixel * 48.0);
          float dust = d + warp * 0.5 + (glow - 0.5) * 0.32 + (knots - 0.5) * 0.13;
          float lane = 1.0 - smoothstep(0.002, 0.049, abs(dust));
          float light = smoothstep(0.28, 0.82, glow * 0.62 + knots * 0.38);
          vec3 tint = mix(vec3(0.37,0.56,1.0), vec3(1.0,0.72,0.56), core * light);
          vec3 fringe = vec3(0.045,0.042,0.12) * exp(-0.45*x*x);
          return (fringe + tint * band * (0.06 + 0.52 * light * light)) * (1.0 - 0.67 * lane);
        }

        float hash(vec3 p) {
          return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
        }
        // one octave of smooth value noise — only ever run on night-sky pixels,
        // where it clumps the Milky Way; 8 hashes is nothing next to the fog march
        float vnoise(vec3 p) {
          vec3 i = floor(p), f = fract(p);
          f = f * f * (3.0 - 2.0 * f);
          return mix(
            mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x),
                mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
            mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x),
                mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y),
            f.z);
        }
        // Look pass (scripts/look_pass.gd): hazed ridges ringing the horizon,
        // so the plate sits in a landscape instead of an empty band of sky.
        // Zero strength paints nothing; the seed and relief follow the world.
        uniform float horizon_ridges = 0.0;
        uniform float horizon_seed = 0.0;
        uniform float horizon_relief = 1.0;
        // The cloud deck marched at half resolution, in its own pass: most of
        // the sky's cost (docs/performance/gpu-headroom.md). Off under fog
        // that covers the whole sky (scripts/landscape_lighting.gd), which
        // Godot applies to that pass as well.
        uniform bool half_res_clouds = true;
        // The stars are real objects in the room (scripts/sky_objects.gd), so
        // the dome leaves out its painted ones. --shader-stars keeps them.
        uniform bool real_stars = false;
        // Under the cloud sea (scripts/sky_below.gd, `--below`) the whole
        // sky is its overcast (zsBelowAir): 0 leaves the sky as it was.
        uniform float below_world = 0.0;
        // Land all round under the eye (the endless flight): on screen the
        // dome under the horizon keeps the horizon's colour, the colour the
        // land's haze fades to, so seen from high up the far land's edge
        // meets sky of its own colour rather than the darker sky under the
        // horizon. The radiance map keeps the dome as it was.
        uniform float ground_horizon = 0.0;
        uniform bool far_side_sky = false;
        uniform float sun_radius = 0.032;
        // Star colour by temperature, t in 0..1: hot blue-white through white
        // and yellow to orange and a rare ember red. Weighted toward white.
        vec3 star_tint(float t) {
          vec3 c = vec3(0.66, 0.77, 1.0);
          c = mix(c, vec3(0.94, 0.96, 1.0), smoothstep(0.14, 0.3, t));
          c = mix(c, vec3(1.0, 0.91, 0.76), smoothstep(0.55, 0.7, t));
          c = mix(c, vec3(1.0, 0.72, 0.46), smoothstep(0.84, 0.92, t));
          c = mix(c, vec3(1.0, 0.55, 0.34), smoothstep(0.97, 0.995, t));
          return c;
        }
        // One lattice of stars. At most one star per cell, kept when its hash
        // clears `keep`. The core is a Gaussian at least a pixel wide
        // (`pixel` is radians per screen pixel), so a star is a sharp point at
        // any field of view rather than a blob that grows as the camera zooms.
        // Brightness is a power law (`spread`): many faint, a few brilliant.
        // The brilliant ones carry a faint halo that the glow picks up.
        vec3 star_layer(vec3 room, float scale, float seed, float keep, float gain, float spread, float pixel, float y) {
          vec3 sp = room * scale;
          vec3 cell = floor(sp);
          float h = hash(cell + seed);
          if (h < keep) return vec3(0.0);
          vec3 pos = cell + 0.2
            + 0.6 * vec3(hash(cell + seed + 17.0), hash(cell + seed + 43.0), hash(cell + seed + 71.0));
          vec3 off = sp - pos;
          float d2 = dot(off, off);
          float sig = max(pixel * scale * 1.4, 0.003);
          float mag = pow(fract(h * 91.7 + seed), spread);
          float b = gain * (0.1 + 2.0 * mag);
          // Scintillation: slow and small overhead, stronger where the air
          // is thick near the horizon line.
          float scint = mix(0.1, 0.4, 1.0 - smoothstep(0.0, 0.6, abs(y)));
          float tw = 1.0 + scint * sin(zs_motion_time * (0.7 + h * 2.3) + h * 40.0)
            * sin(zs_motion_time * (0.45 + h) + h * 9.0);
          float core = exp(-d2 / (2.0 * sig * sig));
          // The halo stays inside the star's cell (a star sits at least 0.2 of a
          // cell from its edge), or the cell's polygon shows round it.
          float halo = exp(-sqrt(d2) / min(sig * 3.0, 0.045)) * 0.22 * smoothstep(0.35, 0.85, mag);
          return star_tint(fract(h * 7.31 + seed * 0.37)) * (core + halo) * b * tw;
        }
        // Four octaves of value noise, for the nebulae. Only ever run inside a
        // nebula's footprint on night pixels.
        float fbm(vec3 p) {
          float sum = 0.0;
          float amp = 0.5;
          for (int i = 0; i < 4; i++) {
            sum += amp * vnoise(p);
            p = p * 2.03 + vec3(1.7, 9.2, 3.1);
            amp *= 0.5;
          }
          return sum;
        }
        // One nebula: a cloud of warped noise inside a soft footprint round
        // `centre` (`radius` in radians). Lit from one side by a star buried in
        // it, so the edges facing the star glow and the far side falls into
        // shadow; its colour drifts from `inner` to `outer` across the cloud,
        // with `rim` where the light catches it. Returns the glow in rgb and
        // the dust that dims whatever lies behind in a.
        vec4 nebula(vec3 room, vec3 centre, float radius, float seed, vec3 inner, vec3 outer, vec3 rim) {
          float away = sqrt(max(2.0 * (1.0 - dot(room, centre)), 0.0));
          float foot = 1.0 - smoothstep(radius * 0.35, radius, away);
          if (foot <= 0.0) return vec4(0.0);
          vec3 p = room * 3.2 + seed;
          vec3 warp = vec3(vnoise(p * 0.8), vnoise(p * 0.8 + 5.3), vnoise(p * 0.8 + 9.1)) - 0.5;
          p += warp * 1.4;
          float d = fbm(p);
          // Toward the buried star, a little way along the sky from the centre.
          vec3 toward = normalize(cross(centre, vec3(0.3, 1.0, 0.2)));
          float ahead = fbm(p + toward * 0.18);
          float lit = clamp((d - ahead) * 5.0 + 0.5, 0.0, 1.0);
          float density = smoothstep(0.38, 0.78, d) * foot;
          vec3 tint = mix(inner, outer, smoothstep(0.1, 0.9, away / radius + (d - 0.5)));
          vec3 glow = mix(tint * (0.35 + 0.65 * lit), rim, pow(lit, 3.0) * 0.6) * density;
          float dust = smoothstep(0.55, 0.75, vnoise(p * 2.6 + 4.0)) * density;
          return vec4(glow, dust);
        }
        // A brilliant star, as true HDR light: a pixel-sharp core, a soft halo
        // and faint four-point glints, twinkling with a slight shift of
        // colour. Returns zero outside a small radius so it costs little.
        vec3 hero_star(vec3 dir, vec3 at, vec3 tint, float power, float seed, float pixel) {
          float away = sqrt(max(2.0 * (1.0 - dot(dir, at)), 0.0));
          if (away > 0.05) return vec3(0.0);
          vec3 side = normalize(cross(at, vec3(0.0, 1.0, 0.0)));
          vec3 up = cross(side, at);
          vec2 o = vec2(dot(dir, side), dot(dir, up));
          float sig = max(pixel * 1.3, 0.0004);
          float core = exp(-away * away / (2.0 * sig * sig));
          float halo = exp(-away / (sig * 5.0)) * 0.12;
          float thin = sig * 0.6;
          float spikes = (exp(-abs(o.y) / thin) * exp(-abs(o.x) / 0.014)
            + exp(-abs(o.x) / thin) * exp(-abs(o.y) / 0.014)) * 0.07;
          float t = zs_motion_time;
          vec3 tw = 1.0 + 0.3 * sin(t * (1.3 + seed) + seed * 17.0 + vec3(0.0, 0.8, 1.6))
            * sin(t * (0.37 + seed * 0.2) + seed * 5.0);
          return tint * tw * (core + halo + spikes) * power;
        }
        // The cloud sea under the plate (shaders/sky_cloud_sea.gdshaderinc),
        // hazing into the sky's colour along the flattened direction, dimmed
        // with the night as the ridges are. Left out of the radiance map, so
        // it lights nothing.
        vec4 cloud_sea_at(vec3 dir) {
          if (cloud_sea <= 0.0 || dir.y > -0.02) return vec4(0.0);
          vec2 seen = normalize(dir.xz + 1e-5);
          float dim = mix(1.0, 0.4, zs_night * zs_celestial_clear);
          vec3 horizon = zsSkyBase(vec3(seen.x, 0.0, seen.y)) * dim;
          vec4 sea = zs_cloud_sea(dir, zsRoomDir(dir), horizon, zsSkyBase(dir) * dim);
          // The bow stands in the rain in front of the sea: the dome lays it
          // under the clouds, so the sea's own colour carries it too.
          if (sea.a > 0.001 && zs_bow > 0.001) sea.rgb = zsApplyBow(sea.rgb / sea.a, dir) * sea.a;
          return sea;
        }
        // Thin high ice above the flight volume. The wind shears long
        // filaments within a much broader broken veil.
        uniform bool high_cirrus = false;
        float cirrus(vec2 at) {
          vec2 q = vec2(dot(at, vec2(0.92, 0.39)), dot(at, vec2(-0.39, 0.92)));
          float curl = wxNoise(vec3(q * 0.82, 6.5));
          q.y += 0.36 * curl + 0.17 * sin(q.x * 1.6 + q.y * 0.6);
          float veil = wxNoise(vec3(q * vec2(0.64, 1.32), 12.2));
          q.y += 0.055 * wxNoise(vec3(q * vec2(4.2, 7.5), 0.8));
          float wisps = wxNoise(vec3(q * vec2(2.9, 7.4), 3.5));
          float fibres = wxNoise(vec3(q * vec2(8.3, 29.0), 8.3));
          float threads = wxNoise(vec3(q * vec2(19.7, 63.0), 9.1));
          return smoothstep(0.43, 0.80, veil) * smoothstep(0.33, 0.84, wisps * 0.54 + fibres * 0.31 + threads * 0.15);
        }

        void sky() {
          // Re-normalize per fragment: the dome's facets span ~15 degrees, and
          // the interpolated varying shrinks to ~0.991 mid-facet — under the
          // sun disc's own dot() threshold, which silently erases it.
          vec3 dir = normalize(EYEDIR);
          // The radiance map draws its half-resolution layer as a whole sky.
          if (AT_HALF_RES_PASS && !AT_CUBEMAP_PASS) {
            vec4 marched = half_res_clouds ? zs_cloud_march(POSITION, dir, FRAGCOORD.xy) : vec4(0.0);
            // The cloud sea lies under the deck. Storybook's is drawn here, at
            // half resolution with it; the others in the full pass below
            // (shaders/sky_cloud_sea.gdshaderinc zs_sea_half_res).
            if (half_res_clouds && zs_sea_half_res()) marched += cloud_sea_at(dir) * (1.0 - marched.a);
            COLOR = marched.rgb;
            ALPHA = marched.a;
          } else {
          float y = dir.y;
          // The stars and the horizon hills are the room's: they stay put while
          // the diorama turns. The sun, moon, meteor, glow and bow already
          // arrive turned (scripts/shared/celestial.gd room_yaw).
          vec3 room = zsRoomDir(dir);
          // The gradient itself is zsSkyGradient (above): the dome is a caller
          // of it like anything else that has to know what colour the sky is.
          // The bow is laid on after the horizon hills, so it crosses them.
          vec3 col = zsSkyBase(ground_horizon > 0.0 && !AT_CUBEMAP_PASS && dir.y < 0.0 ? normalize(vec3(dir.x, dir.y * (1.0 - ground_horizon), dir.z)) : dir);

          // Low sun seen from the pass. A belt of warm air below the
          // cirrus fades away as the eye descends into either valley.
          if (far_side_sky && !AT_CUBEMAP_PASS) {
            float pass = 1.0 - smoothstep(550.0,2400.0,length(POSITION.xz - vec2(8550.0,-465.0)));
            float low = smoothstep(-0.055,0.07,zs_sun_direction.y) * (1.0-smoothstep(0.23,0.46,zs_sun_direction.y));
            float belt = pass * smoothstep(180.0,650.0,POSITION.y) * low * zs_celestial_clear;
            vec3 rose = mix(vec3(1.0,0.74,0.69),vec3(0.53,0.55,0.81),smoothstep(0.025,0.245,y));
            col = mix(col,rose,0.71 * belt * (1.0-smoothstep(0.19,0.59,y)));
          }

          if (high_cirrus && y > 0.035 && zs_daylight > 0.0 && POSITION.y < 3600.0) {
            vec2 at = (POSITION.xz + dir.xz * (3600.0 - POSITION.y) / y - zs_wind_offset * 1.6) / 2600.0;
            float high = far_side_sky ? (1.0-smoothstep(550.0,2400.0,length(POSITION.xz - vec2(8550.0,-465.0)))) * smoothstep(180.0,650.0,POSITION.y) : 0.0;
            float haze = cirrus(at) * mix(smoothstep(0.05, 0.27, y),2.1*smoothstep(0.04,0.18,y),high) * zs_daylight * zs_celestial_clear * (1.0 - smoothstep(2400.0, 3600.0, POSITION.y));
            vec3 ice = mix(vec3(1.0, 0.74, 0.61), vec3(0.95, 0.97, 1.0), smoothstep(0.05, 0.48, zs_sun_direction.y));
            col = mix(col, ice, 0.33 * haze);
          }

          // Stars: candidates on 3D lattices the dome slices through — round
          // dots, per-star brightness and a slow twinkle. Two lattices: a
          // coarse one for the named-feeling bright stars (a few of them warm —
          // real skies aren't monochrome) and a fine one for the dust that
          // makes a dark sky read FULL. Faded at the horizon the way air fades
          // them, and everything in here is gated to night-sky pixels only.
          // No horizon cutoff: the diorama FLOATS, and the default camera looks
          // down on it, so almost all the visible "sky" is the dome below y=0 —
          // a fade at the horizon line blanks the stars from the only band the
          // player ever sees. Stars run deep below the horizon and only thin
          // out toward the void under the slab.
          float starK = zs_night * zs_celestial_clear * smoothstep(-0.55, -0.2, y);
          // Radians per screen pixel, taken before any branch so the
          // derivative is defined.
          float pixel = max(length(fwidth(dir)), 1e-5);
          // Night light that must bloom (hero stars, the meteor's head) is
          // gathered here and added as HDR after the display conversion.
          vec3 skyHdr = vec3(0.0);
          // Deep night: the dome sinks toward true black, keeping a breath of
          // indigo overhead and a faint airglow along the horizon, so the
          // stars and nebulae sit on black rather than navy.
          float deep = zs_night * zs_celestial_clear;
          if (deep > 0.001 && real_stars) {
            // With the real stars, the night is the chosen style's
            // (shaders/night_sky.gdshaderinc).
            col = zs_night_dome(col, y, deep);
          } else if (deep > 0.001) {
            float keep = mix(0.22, 0.5, exp(-abs(y) / 0.07));
            vec3 night = col * keep * mix(vec3(1.0), vec3(0.85, 0.9, 1.25), smoothstep(0.1, 0.8, y));
            night += vec3(0.02, 0.05, 0.035) * exp(-abs(y) / 0.035) * 0.35;
            col = mix(col, night, deep);
          }
          col += zsNightLights(dir);
          if (starK > 0.001 && real_stars) {
            // The Milky Way and the style's veils.
            // Only well into the night: at dusk and in the blue hour the
            // stars come out first (scripts/shared/celestial.gd BLUE_NIGHT).
            vec3 galaxy = flight_night ? flight_galaxy(room, pixel) : zs_night_light(room, pixel);
            col += galaxy * starK * smoothstep(0.4, 0.8, zs_night);
          }
          if (starK > 0.001) {
            float veil = 1.0;
            float mwBand = 0.0;
            if (!real_stars) {
            // The Milky Way: a tilted great-circle band, clumped by smooth
            // noise so it reads as spilled light, not an airbrushed stripe.
            // One side of it swells warm toward the galactic centre, and a
            // dark rift of dust runs down its spine.
            vec3 mwN = normalize(vec3(0.6, 0.25, 0.75));
            float mwD = dot(room, mwN);
            mwBand = exp(-mwD * mwD / 0.045);
            float mwSpine = exp(-mwD * mwD / 0.009);
            vec3 mwC = normalize(cross(mwN, vec3(0.0, 1.0, 0.0)));
            float bulge = pow(max(dot(room, mwC), 0.0), 3.0);
            float mwClump = vnoise(room * 9.0) * 0.65 + vnoise(room * 23.0) * 0.35;
            float mw = mwBand * (0.3 + 0.7 * smoothstep(0.32, 0.8, mwClump));
            float rift = smoothstep(0.42, 0.72, vnoise(room * 13.0 + 3.1)) * mwSpine;
            vec3 mwCol = mix(vec3(0.4, 0.52, 1.0), vec3(1.0, 0.78, 0.5), bulge * (0.4 + 0.6 * mwSpine));
            col += mwCol * mw * (1.0 - 0.85 * rift) * (0.09 + 0.1 * bulge) * starK;
            // Faint nebular colour caught in the band: rose and teal.
            float neb = smoothstep(0.55, 0.9, vnoise(room * 5.0 + 11.0));
            vec3 nebCol = mix(vec3(0.55, 0.14, 0.38), vec3(0.08, 0.34, 0.42), smoothstep(0.3, 0.7, vnoise(room * 3.0)));
            col += nebCol * neb * mwBand * 0.035 * starK;

            // Nebulae: three placed clouds, each softly shaded by a star
            // inside it. Their dust dims the stars behind.
            vec4 nebA = nebula(room, normalize(vec3(-0.55, 0.42, 0.72)), 0.42, 3.7,
              vec3(0.55, 0.12, 0.4), vec3(0.1, 0.22, 0.5), vec3(1.0, 0.62, 0.55));
            vec4 nebB = nebula(room, normalize(vec3(0.74, 0.18, -0.62)), 0.34, 11.2,
              vec3(0.05, 0.4, 0.45), vec3(0.12, 0.14, 0.45), vec3(0.95, 0.85, 0.55));
            vec4 nebC = nebula(room, normalize(mwC + mwN * 0.08), 0.3, 21.5,
              vec3(0.6, 0.3, 0.12), vec3(0.4, 0.1, 0.25), vec3(1.0, 0.8, 0.5));
            float dust = clamp(nebA.a + nebB.a + nebC.a, 0.0, 1.0);
            col *= 1.0 - 0.45 * dust * starK;
            col += (nebA.rgb + nebB.rgb + nebC.rgb) * 0.3 * starK;
            veil = 1.0 - 0.6 * dust;
            }

            if (!real_stars) {
              // Three lattices: a sparse one for the named-feeling bright stars,
              // a middle one, and a fine dust that fills the Milky Way's band,
              // which is what the band actually IS.
              col += star_layer(room, 46.0, 0.0, 0.7, 1.3, 5.0, pixel, y) * starK * veil;
              col += star_layer(room, 97.0, 5.0, mix(0.74, 0.45, mwBand), 0.55, 4.0, pixel, y) * starK * veil;
              col += star_layer(room, 190.0, 9.0, mix(0.86, 0.5, mwBand), 0.22, 3.0, pixel, y) * starK * veil;

              // A handful of brilliant stars, placed, not hashed: the few
              // points the eye lands on first.
              float heroK = starK * veil;
              skyHdr += hero_star(room, normalize(vec3(-0.32, 0.55, 0.77)), vec3(0.75, 0.85, 1.0), 2.6, 0.13, pixel) * heroK;
              skyHdr += hero_star(room, normalize(vec3(0.61, 0.35, 0.71)), vec3(1.0, 0.8, 0.55), 2.0, 0.41, pixel) * heroK;
              skyHdr += hero_star(room, normalize(vec3(0.12, 0.82, -0.56)), vec3(0.95, 0.97, 1.0), 2.3, 0.77, pixel) * heroK;
              skyHdr += hero_star(room, normalize(vec3(-0.83, 0.12, -0.54)), vec3(1.0, 0.62, 0.42), 1.6, 0.29, pixel) * heroK;
              skyHdr += hero_star(room, normalize(vec3(0.9, -0.1, 0.42)), vec3(0.7, 0.8, 1.0), 1.8, 0.93, pixel) * heroK;
              skyHdr += hero_star(room, normalize(vec3(-0.4, -0.15, -0.9)), vec3(1.0, 0.95, 0.85), 1.5, 0.57, pixel) * heroK;
            }

            // The shooting star. The resident follows this same CPU-owned
            // head position. A tapered trail, teal-green as meteors burn,
            // flickering as it breaks up, behind a head that blooms.
            if (zs_meteor_head.w > 0.0) {
              vec3 mHead = zs_meteor_head.xyz;
              vec3 mTail = zs_meteor_tail;
              vec3 seg = mHead - mTail;
              float u = clamp(dot(dir - mTail, seg) / (dot(seg, seg) + 1e-6), 0.0, 1.0);
              // Back onto the sphere: the chord sags inside it, by more than
              // the trail is wide, which blanked the middle of the trail.
              vec3 cp = normalize(mTail + seg * u);
              float dd = length(dir - cp);
              float width = max(mix(0.0003, 0.00145, u), pixel * 0.52);
              float streak = exp(-dd * dd / (2.0 * width * width));
              float env = zs_meteor_head.w;
              float flicker = 0.9 + 0.1 * sin(u * 110.0 - zs_motion_time * 45.0);
              vec3 trail = mix(vec3(0.36, 0.73, 0.86), vec3(0.94, 0.98, 1.0), smoothstep(0.6, 1.0, u));
              float along = smoothstep(0.0, 0.5, u) * (0.4 + 0.6 * u) * flicker * env * starK;
              col += trail * streak * along * 0.7;
              skyHdr += trail * streak * along * 2.2;
              float headAway = length(dir - mHead);
              float headSig = max(pixel * 1.05, 0.0009);
              skyHdr += vec3(0.9, 0.97, 1.0) * (exp(-headAway * headAway / (2.0 * headSig * headSig)) * 6.0
                + exp(-headAway / 0.005) * 0.5) * env * starK;
            }
          }

          // The sun: a limb-darkened disc, white-gold at its heart and deeper
          // at its edge, in a tight corona and a warm aureole that grows as it
          // sinks. The glow is display colour; the disc's own light is HDR
          // (sunHdr, below). Fades once it is genuinely under the horizon.
          float sE = zs_sun_direction.y;
          float sd = dot(dir, zs_sun_direction);
          float sunVis = zs_celestial_clear * smoothstep(-0.06, 0.01, sE);
          float high = smoothstep(0.02, 0.4, sE);
          float sunAng = sqrt(max(2.0 * (1.0 - sd), 0.0));
          float disc = 1.0 - smoothstep(sun_radius - pixel, sun_radius + pixel, sunAng);
          float mu = sqrt(max(1.0 - (sunAng / sun_radius) * (sunAng / sun_radius), 0.0));
          vec3 coreCol = mix(vec3(1.0, 0.92, 0.72), vec3(1.0, 0.98, 0.92), high);
          vec3 limbCol = mix(vec3(1.0, 0.66, 0.32), vec3(1.0, 0.9, 0.72), high);
          vec3 discCol = mix(limbCol, coreCol, pow(mu, 0.55)) * 0.98;
          vec3 glowCol = mix(vec3(1.0, 0.42, 0.12), vec3(1.0, 0.8, 0.52), high);
          float beyond = max(sunAng - sun_radius, 0.0);
          float corona = exp(-beyond / 0.006) * 0.9 + exp(-beyond / 0.035) * 0.3;
          float aureole = exp(-sunAng / 0.16) * mix(0.16, 0.07, high);
          col += glowCol * (corona + aureole) * (1.0 - disc) * sunVis;
          col = mix(col, discCol * 0.9, disc * sunVis);
          // The disc's own light, added as true HDR after the display
          // conversion below: the round trip through the inverse tonemap tops
          // out short of white, which left the disc a flat grey inside a
          // brighter rim. This tonemaps to a white-hot heart with a warm limb
          // and gives the glow something to bloom.
          vec3 sunHdr = (discCol * disc * mix(mix(1.1, 8.0, high), mix(2.4, 30.0, high), pow(mu, 0.7))
            + glowCol * exp(-beyond / 0.004) * (1.0 - disc) * 2.5) * sunVis;

          // The moon: smaller and cooler, in phase. The disc is shaded as a
          // sphere lit by the sun, so its terminator follows the month
          // (scripts/shared/celestial.gd moon_age) with a faint earthshine on the dark
          // side and soft grey seas. Its glow and HDR light follow the lit
          // share. Faintly there by day, full presence at night.
          float md = dot(dir, zs_moon_direction);
          float moonAng = sqrt(max(2.0 * (1.0 - md), 0.0));
          float moonVis = zs_celestial_clear * smoothstep(-0.04, 0.03, zs_moon_direction.y) * mix(0.15, 1.0, zs_night);
          float moonLit = 0.5 - 0.5 * dot(zs_moon_direction, zs_sun_direction);
          float moon_radius = zs_moon_radius();
          float moonEdge = flight_night ? pixel * 0.75 : max(pixel * 1.5, 0.002);
          float moon = 1.0 - smoothstep(moon_radius - moonEdge, moon_radius + moonEdge, moonAng);
          if (moon > 0.0 && moonVis > 0.0) {
            vec3 mSide = normalize(cross(zs_moon_direction, vec3(0.0, 1.0, 0.0)));
            vec3 mUp = cross(mSide, zs_moon_direction);
            vec2 mo = vec2(dot(dir, mSide), dot(dir, mUp)) / moon_radius;
            vec3 mN = mSide * mo.x + mUp * mo.y - zs_moon_direction * sqrt(max(1.0 - dot(mo, mo), 0.0));
            float lit = smoothstep(-0.06, 0.1, dot(mN, zs_sun_direction));
            float seas = 1.0 - 0.3 * smoothstep(0.45, 0.75, vnoise(vec3(mo * 2.6, 3.7)));
            if (flight_night) {
              seas = lunar_surface(mo, pixel / moon_radius);
              col *= 1.0 - moon * moonVis * zs_night;
            }
            float face = mix(0.035, seas, lit);
            // Kept under the display ceiling so the seas survive; only a
            // breath of HDR on the lit part, for the glow.
            col += vec3(0.86, 0.92, 1.0) * moon * face * 0.9 * moonVis;
            skyHdr += vec3(0.86, 0.92, 1.0) * moon * lit * seas * 0.12 * moonVis * zs_night;
          }
          col += vec3(0.5, 0.6, 0.8) * 0.06 * pow(max(md, 0.0), 160.0) * moonVis * zs_night * moonLit;
          // A thin silver corona hugging the disc.
          col += vec3(0.7, 0.8, 1.0) * exp(-max(moonAng - (moon_radius - 0.005), 0.0) / 0.006) * 0.22 * (1.0 - moon) * moonVis * zs_night * moonLit;
          // With the real stars, a wide soft glow, faintly rose, that the
          // moon lights round itself in the air.
          if (real_stars)
            col += vec3(0.78, 0.72, 0.8) * (exp(-moonAng / 0.07) * 0.09 + exp(-moonAng / 0.25) * 0.035) * (1.0 - moon) * moonVis * zs_night * (0.3 + 0.7 * moonLit);

          // Horizon ridges, far to near, each a step deeper into the haze and
          // pale at its feet where valley mist would lie. Painted over the sun
          // and moon so they set behind the hills; faded out below the horizon
          // so the void under the floating plate stays sky.
          if (horizon_ridges > 0.0 && y > -0.14 && y < 0.12) {
            vec2 around = normalize(room.xz + 1e-5);
            vec2 seen = normalize(dir.xz + 1e-5);
            // Hills sink into the night with the dome, or they stand as a navy band.
            vec3 flat_dir = normalize(vec3(seen.x, 0.0, seen.y));
            vec3 horizon = zsSkyBase(flat_dir) * mix(1.0, 0.4, deep);
            float below = smoothstep(-0.14, -0.04, y);
            for (int k = 0; k < 3; k++) {
              float layer = float(k);
              float top = zs_ridge_top(around, layer, horizon_seed, horizon_relief);
              float cover = smoothstep(top + 0.0015, top - 0.0015, y) * below;
              float haze = mix(0.28, 0.62, layer * 0.5) * mix(0.55, 1.0, smoothstep(top - 0.05, top, y));
              col = mix(col, mix(horizon, horizon * vec3(0.58, 0.64, 0.76), haze), cover * horizon_ridges);
            }
          }

          col = zsApplyBow(col, dir);

          vec4 cloud = half_res_clouds && !AT_CUBEMAP_PASS ? HALF_RES_COLOR : zs_cloud_march(POSITION, dir, FRAGCOORD.xy);
          // The Opal and Mystic seas are drawn here at full resolution, so
          // their billows stay crisp-soft (upscaled, they went soft and muddy).
          if (!AT_CUBEMAP_PASS && (!half_res_clouds || !zs_sea_half_res())) cloud += cloud_sea_at(dir) * (1.0 - cloud.a);
          col = col * (1.0 - cloud.a) + cloud.rgb;
          if (below_world > 0.0) {
            col = mix(col, zsBelowAir(dir), below_world);
            cloud.a = mix(cloud.a, 1.0, below_world);
          }
          // Keep the hue where light overflows: scale the colour down to fit
          // rather than clipping each channel, which bleached the sun white.
          col = max(col, vec3(0.0));
          col *= 0.98 / max(max(max(col.r, col.g), col.b), 0.98);
          COLOR = scene_linear_for_display(col) + (sunHdr + skyHdr) * (1.0 - cloud.a) / zs_exposure;
          }
}
