shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;

// A depth-tested streak and a separate incandescent tip in one draw.
// Local +Z follows the swept path backwards, never ahead of a hit.
varying float intensity;
varying float visibility;

void vertex() {
	vec3 base = MODELVIEW_MATRIX[3].xyz;
	vec3 reach = MODELVIEW_MATRIX[2].xyz;
	vec3 eye = base;
	vec2 p = UV * 2.0 - 1.0;
	intensity = length(MODEL_MATRIX[0].xyz);
	float pixel = 2.0 * max(0.0,-base.z) / (PROJECTION_MATRIX[1][1]*VIEWPORT_SIZE.y);
	if (UV2.x > 0.5) {
		float size = clamp(14.0*pixel,0.32,2.1);
		eye.xy += p*size*vec2(1.41,1.0);
		visibility = step(0.9,intensity);
	} else {
		vec3 sight = base / max(0.001,length(base));
		vec3 axis = reach / max(0.001,length(reach));
		vec3 right = cross(sight,axis);
		float across = length(right);
		right = across > 0.0001 ? right / across : vec3(1.0,0.0,0.0);
		vec3 along = cross(right,sight);
		eye += reach*UV.y;
		// Preserve a short dash in the line of fire. Blend into a glint
		// at exact alignment, where the projected direction flips.
		float shortfall = max(0.0,35.0*pixel - length(reach)*across);
		eye += along*min(shortfall,0.35*length(reach))*UV.y*smoothstep(0.002,0.031,across);
		float px = 2.0 * max(0.0,-eye.z) / (PROJECTION_MATRIX[1][1]*VIEWPORT_SIZE.y);
		float radius = clamp(8.5*px,0.17,1.55);
		eye += right*p.x*radius*(1.0-0.62*UV.y);
		visibility = smoothstep(0.05,1.5,length(reach));
	}
	visibility *= smoothstep(1.45,5.0,-eye.z);
	VERTEX = eye;
}

void fragment() {
	vec2 p = UV*2.0-1.0;
	bool tip = UV2.x > 0.5;
	float d = tip ? length(p*vec2(1.5,1.0)) : abs(p.x);
	float tail = tip ? 1.0 : 1.0-smoothstep(0.32,1.0,UV.y);
	float core = 1.0-smoothstep(0.07,0.25,d);
	float halo = 1.0-smoothstep(0.28,0.79,d);
	vec3 c = mix(vec3(0.39,0.038,0.004),vec3(1.21,0.50,0.015),1.0-smoothstep(0.24,0.46,d));
	c = mix(c,vec3(1.64,1.43,0.97),core*tail);
	float alpha = halo * tail * (tip ? 1.0 : 0.95);
	if (tip) {
		float star = exp2(-abs(p.y)*22.0)*(1.0-smoothstep(0.16,0.96,abs(p.x)));
		alpha = max(alpha, star);
		c += vec3(1.3,0.82,0.17)*star;
	}
	ALBEDO = OUTPUT_IS_SRGB ? c : c*c;
	ALPHA = alpha * visibility * intensity;
}
