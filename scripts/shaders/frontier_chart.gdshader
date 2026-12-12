shader_type canvas_item;
render_mode unshaded;

// One clipped disc for both views. Farm blocks, roads, pivot fields and dry
// channels follow the same world coordinates as wafra_land and its terrain.
uniform vec2 centre;
uniform vec2 heading;
uniform float span;
uniform float metres_per_pixel;
uniform float bounds;
uniform vec3 eye;
uniform vec3 forecast;

float stripe(float distance_m, float width_m) {
	float edge = (abs(distance_m) - width_m) / metres_per_pixel;
	return 1.0 - smoothstep(-0.6, 0.6, edge);
}

void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	vec2 p = centre + mat2(heading, vec2(-heading.y, heading.x)) * uv * span;
	float px = metres_per_pixel;
	float r = length(p);
	vec2 d = min(abs(p), abs(abs(p) - 480.0));
	float road = min(min(d.x, d.y), abs(r - 792.0));
	float wadi = 224.0 + sin(p.y * PI / 240.0) * 34.0 * smoothstep(14.0, 95.0, abs(mod(p.y + 240.0, 480.0) - 240.0));
	float channel = abs(abs(p.x) - wadi);
	float dunes = 7.2 + 6.0 * sin(p.x * 0.017 - p.y * 0.023)
		+ 4.8 * cos(p.y * 0.036 + p.x * 0.018) + 2.2 * sin(p.x * 0.06 + p.y * 0.033);
	vec3 col = mix(vec3(0.09, 0.15, 0.2), vec3(0.28, 0.35, 0.38), clamp(dunes / 20.0, 0.0, 1.0));
	col += 0.055 * (1.0 - smoothstep(0.0, max(px * 0.33, 0.2), abs(mod(dunes, 6.0) - 3.0)));
	col = mix(col, vec3(0.22, 0.32, 0.27), stripe(length(abs(p) - vec2(640.0, 356.0)), 63.0));
	col = mix(col, vec3(0.13, 0.32, 0.32), stripe(max(d.x, d.y), 106.0));
	col = mix(col, vec3(0.21, 0.45, 0.38), stripe(max(abs(d.x - 61.0), abs(d.y - 61.0)), 39.0));
	col = mix(col, vec3(0.48, 0.36, 0.25), stripe(channel, 45.0));
	col = mix(col, vec3(0.22, 0.16, 0.14), stripe(channel, 27.0));
	col = mix(col, vec3(0.06, 0.10, 0.15), stripe(road, 12.0 + px));
	col = mix(col, vec3(0.64, 0.68, 0.69), stripe(road, 9.0));
	col = mix(col, vec3(0.94, 0.78, 0.41), stripe(road, 0.8) * step(channel, 38.0));
	col = mix(col, vec3(0.04, 0.06, 0.08), smoothstep(bounds - px, bounds, r));

	float edge = length(p - eye.xy) - eye.z;
	float next_edge = length(p - forecast.xy) - forecast.z;
	float hatch = step(4.0, mod((uv.x + uv.y) * span / px, 8.0));
	col = mix(col, vec3(0.61, 0.19, 0.095), step(0.0, edge) * (0.55 + 0.12 * hatch));
	col = mix(col, vec3(1.0, 0.68, 0.27), stripe(edge, px * 1.1));
	float dash = fract(atan(p.y - forecast.y, p.x - forecast.x + 0.0001) * 36.0 / TAU);
	col = mix(col, vec3(0.48, 1.0, 0.82), stripe(next_edge, px * 1.05) * step(0.37, dash));
	COLOR = vec4(col, 1.0 - smoothstep(span - px, span, length(uv) * span));
}
