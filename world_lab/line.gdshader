shader_type spatial;
// Every edge of a drawn mesh, as a pen line. One quad per edge, turned to the lens here: creases always show, the round ones only while they are the
// outline. Width is counted in pixels and breathes with pen pressure, so it is ink from any distance.
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, ambient_light_disabled;
#include "res://world_lab/line.gdshaderinc"
