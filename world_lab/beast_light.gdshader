shader_type spatial;
// The dragon on a phone: it ends at the water. What shows through the water is a second drawing (beast_under.gdshader).
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
#define PEEP 0.06
#include "res://world_lab/beast.gdshaderinc"
