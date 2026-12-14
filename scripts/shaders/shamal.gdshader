shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never;

// One hollow cylinder, lit like a rolling dust front. The texture is generated
// once. Warp and backlight its octaves here rather than spawning particles all
// around an arena. At close range let the chase camera look through the wall.
uniform sampler2D noise_map : repeat_enable, filter_linear_mipmap;
uniform sampler2D relief : repeat_disable, filter_linear;
uniform vec2 grid = vec2(0.);
uniform float elapsed;
uniform float pressure;
uniform float edge_size;
varying float height;

void vertex() {
	height = VERTEX.y + 21.0;
	if (grid.x > 0.0) {
		vec2 pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
		VERTEX.y += textureLod(relief, 0.5 + pos / grid.x, 0.0).r * grid.y;
	}
}

void fragment() {
	float a = UV.x;
	float y = height * 0.025;
	float t = elapsed * (0.022 + 0.012 * pressure);
	vec2 p = vec2(a * 6.0, y * 0.7);
	float swirl = texture(noise_map, p + vec2(t, -0.45 * t)).r;
	vec2 wind = vec2(0.1 * swirl, 0.22 * swirl);
	float billow = texture(noise_map, 2.0 * p + wind + vec2(-0.6 * t, -t)).r;
	float grain = texture(noise_map, 7.0 * p + 0.4 * wind + vec2(-5.0 * t, -t)).r;
	float haze = swirl * 0.36 + billow * 0.50 + grain * 0.14;
	float crest = 0.24 + 0.74 * swirl + 0.26 * billow;
	float opacity = 1.0 - smoothstep(crest - 0.49, crest + 0.22, y);
	vec3 terracotta = mix(vec3(0.13, 0.042, 0.10), vec3(1.02, 0.42, 0.15), smoothstep(0.24, 0.79, haze));
	vec3 sun = vec3(1.40, 0.81, 0.40) * smoothstep(crest - 0.39, crest, y);
	vec3 color = terracotta + sun;
	float stripe = 1.0 - smoothstep(0.06, 0.28, abs(height - 0.44));
	float subline = 1.0 - smoothstep(0.015, 0.08, abs(height - 1.02));
	float tick = 1.0 - smoothstep(0.005, 0.022, abs(fract(a * 48.0 + 0.01 * height) - 0.5));
	float hashes = step(0.55, fract(a * 144.0 + height * 0.46 - t));
	float ribbon = stripe + subline * hashes + tick * (1.0 - smoothstep(1.0, 5.5, height));
	color += vec3(2.4, 1.0, 0.18) * ribbon;
	ALBEDO = color;
	float strength = 0.24 + 0.45 * haze + 0.10 * pressure;
	float close_fade = smoothstep(2.4, 15.0, length(VERTEX));
	ALPHA = min(1.0, opacity * (strength * close_fade + ribbon * 0.55)) * smoothstep(0.0, 2.0, edge_size);
}
