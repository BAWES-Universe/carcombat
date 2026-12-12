shader_type spatial;
render_mode cull_disabled;

uniform sampler2D turbulence : repeat_enable, filter_linear_mipmap;
varying vec3 point;

void vertex() {
	// Fold down one side of the roof and buckle the front end.
	vec3 p = VERTEX;
	float front = smoothstep(1.0, 2.7, -p.z);
	float fold = smoothstep(0.32, 1.34, p.y);
	p.y -= fold * (0.44 + 0.2 * p.x);
	p.y += front * (0.09 * sin(12.0 * p.z) + 0.03);
	p.x += fold * 0.22 + front * 0.14;
	p.z += front * 0.56;
	VERTEX = p;
	point = p;
}

void fragment() {
	vec2 uv = vec2(point.z + point.y * 0.67, point.x + point.y) * 0.56;
	float scale = texture(turbulence, uv).r;
	float ash = texture(turbulence, uv * 4.3).r;
	float flake = scale + ash * 0.42;
	ALBEDO = mix(vec3(0.036, 0.039, 0.047), vec3(0.24, 0.15, 0.072),
			smoothstep(0.46, 0.97, flake));
	METALLIC = 0.5;
	ROUGHNESS = 0.42 + ash * 0.47;
	// Hot metal shows through the broken scale and along the seam of
	// the crumpled engine bay. Flicker out of phase across the shell.
	float pulse = 0.76 + 0.24 * sin(TIME * 6.3 + point.z * 6.0 + scale * 5.0);
	float fractures = 1.0 - smoothstep(0.0, 0.053, abs(flake - 0.96));
	float ember = smoothstep(0.83, 1.10, flake) + fractures * 0.86;
	float heat = smoothstep(-0.27, 0.63, point.y) * (0.48 + 0.52 * smoothstep(0.56, 1.3, -point.z));
	EMISSION = vec3(3.9, 0.43, 0.032) * ember * pulse * heat;
}
