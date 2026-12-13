shader_type canvas_item;
render_mode unshaded;

// The two seats share a world-space atlas. Only the view and the storm move.
// Heading is the first column of the inverse of the HUD projection.
uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform vec2 centre;
uniform vec2 heading;
uniform vec2 look;
uniform float span;
uniform float metres_per_pixel;
uniform float bounds;
uniform bool local_view;
uniform bool dust;
uniform vec3 eye;
uniform vec3 forecast;

float stripe(float distance_m, float width_m) {
	float edge = (abs(distance_m) - width_m) / metres_per_pixel;
	return 1.0 - smoothstep(-0.6, 0.6, edge);
}

void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	vec2 p = centre + mat2(heading, vec2(-heading.y, heading.x)) * uv * span;
	vec3 col = texture(atlas, 0.5 + 0.5 * p / bounds).rgb;
	float px = metres_per_pixel;
	float r = length(uv);
	if (max(abs(p.x), abs(p.y)) > bounds) {
		col = vec3(0.043, 0.102, 0.149);
	}
	if (local_view) {
		// A translucent cone shows where this seat's camera is actually looking,
		// including ball, rear and free look. The solid arrow is the car.
		float edge = dot(uv, look) - r * 0.635;
		float beam = smoothstep(-0.015, 0.015, edge) * (1.0 - r * 0.75);
		col += vec3(0.01, 0.20, 0.23) * (beam + stripe(edge * span, px * 0.5) * 0.65);
		col += vec3(0.10, 0.15, 0.16) * stripe((r - 0.5) * span, px * 0.4);
	}
	if (dust) {
		float edge = length(p - eye.xy) - eye.z;
		float next_edge = length(p - forecast.xy) - forecast.z;
		float hatch = step(5.0, mod((uv.x + uv.y) * span / px, 9.0));
		col = mix(col, vec3(0.68, 0.16, 0.08), step(0.0, edge) * (0.43 + 0.13 * hatch));
		col = mix(col, vec3(1.0, 0.68, 0.27), stripe(edge, px * 1.4));
		float dash = fract(atan(p.y - forecast.y, p.x - forecast.x + 0.0001) * 36.0 / TAU);
		col = mix(col, vec3(0.48, 1.0, 0.82), stripe(next_edge, px * 1.15) * step(0.32, dash));
	}
	COLOR = vec4(col, 1.0 - smoothstep(span - px, span, r * span));
}
