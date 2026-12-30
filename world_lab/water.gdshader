shader_type spatial;
// The lake for a graphics card: it mirrors the picture itself (screen), marched along the reflected ray, and bends what lies under it. See water.gdshaderinc.
render_mode unshaded, fog_disabled, shadows_disabled, depth_draw_opaque, skip_vertex_transform;
#include "res://world_lab/water.gdshaderinc"
