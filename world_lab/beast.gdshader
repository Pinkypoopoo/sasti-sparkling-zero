shader_type spatial;
// The dragon of the deep, what one sees of it over the water; see beast.gdshaderinc. A graphics card looks through the water at the rest of it by itself (water.gdshader).
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
#define PEEP 11.0
#include "res://world_lab/beast.gdshaderinc"
