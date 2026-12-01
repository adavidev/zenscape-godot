shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;
// The island town's pieces shared by every style (scripts/island_town/
// med_kit.gd `shared`): as shaders/island_town.gdshader, but a vertex's
// colour is a row of the style palette (zs_palette), the style read from
// the instance's custom alpha, so one MultiMesh a piece draws all four
// styles (scripts/island_town/med_town.gd).
#define ZS_FOLK_VERTEX_COLOR
#define ZS_PALETTE
#define ZS_INSTANCE_TINT
#define ZS_STUCCO
// Lit windows at night (scripts/city/building_lights.gd).
#define ZS_WINDOW_GLOW
#include "res://shaders/folk_surface.gdshaderinc"
