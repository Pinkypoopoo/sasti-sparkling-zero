shader_type spatial;
// The dragon on a phone, under the water: laid over the finished water, paler the deeper it is.
render_mode unshaded, cull_back, fog_disabled, shadows_disabled, blend_mix, depth_draw_never;
#define UNDER
#include "res://world_lab/beast.gdshaderinc"
