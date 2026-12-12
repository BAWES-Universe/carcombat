shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, shadows_disabled;

// Clipped at the base, with one travelling pulse. No added particle emitters.
uniform vec3 signal_color : source_color;
uniform float height;
uniform float badge_height = 1.5;
varying float altitude;

void vertex() {
	altitude = VERTEX.y / height + 0.5;
}
void fragment() {
	float pulse = fract(altitude*1.7 - TIME*0.64);
	float shine = 1.0 - smoothstep(0.0,0.09,abs(pulse-0.5));
	ALBEDO = signal_color * (1.15 + shine*2.0);
	// Keep the bright column off the enamel so even a sunlit white
	// projectile reads against a dark plate in either chase camera.
	float gap = smoothstep(0.7, 1.0, abs(altitude * height - badge_height) / badge_height);
	ALPHA = gap * (1.0-altitude)*(0.35 + 0.25 * pow(abs(dot(NORMAL,VIEW)), 4.0));
}
