shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;
// The island town's buildings (scripts/island_town/med_kit.gd): faceted
// pieces coloured by their vertices, lit as the folk and the ruins are
// (shaders/folk_surface.gdshaderinc). The whitewash and the pastel walls
// (vertex alpha 1) take the building's own colour from the instance's
// custom data (scripts/island_town/med_town.gd), plastered (ZS_STUCCO);
// trim, glass, wood and
// tile (alpha 0) keep theirs. Without custom data a wall stays white.
#define ZS_FOLK_VERTEX_COLOR
#define ZS_INSTANCE_TINT
// Troweled plaster: mottle and bump on the walls (stucco_* uniforms).
#define ZS_STUCCO
// Lit windows at night (scripts/city/building_lights.gd).
#define ZS_WINDOW_GLOW
#include "res://shaders/folk_surface.gdshaderinc"
