shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://scripts/shaders/shot_flash.gdshaderinc"

uniform vec4 ink : source_color;
varying float seed;

void vertex() {
	mat4 mv = MODELVIEW_MATRIX;
	seed = fract(dot(MODEL_MATRIX[3].xyz, vec3(0.819, 0.153, 0.331)));
	mv[0] = vec4(length(mv[0].xyz), 0.0, 0.0, 0.0);
	mv[1] = vec4(0.0, length(mv[1].xyz), 0.0, 0.0);
	MODELVIEW_MATRIX = mv;
}

void fragment() {
	vec4 flash = shot_flash(UV * 2.0 - 1.0, ink.rgb, seed);
	ALBEDO = flash.rgb;
	ALPHA = flash.a;
}
