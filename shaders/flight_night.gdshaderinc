#ifndef ZS_FLIGHT_NIGHT
#define ZS_FLIGHT_NIGHT
// The dome and star sprites share the limb so a star cannot shine through it.
uniform bool flight_night = false;
float zs_moon_radius() {
    return flight_night ? mix(0.024, 0.041, smoothstep(0.0, 0.72, zs_night)) : 0.024;
}
#endif
