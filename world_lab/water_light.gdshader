shader_type spatial;
// The lake for a phone. It asks nothing of the finished picture (that would make the phone draw everything into memory and read it back): the drawn city and the
// moon are mirrored by looking them up, whoever stands in it by a few numbers, and the ground shows through because the water is simply laid over it.
render_mode unshaded, fog_disabled, shadows_disabled, blend_mix, depth_draw_never, skip_vertex_transform;
#define LIGHT
#include "res://world_lab/water.gdshaderinc"
