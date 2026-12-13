shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, shadows_disabled;

// One atlas/material across the field. Each local camera supplies its own
// target. A floating icon is never cover, even when it fills the sight.
uniform sampler2D sheet : source_color, filter_linear_mipmap;
uniform vec3 eye_a;
uniform vec4 eye_b;
uniform vec4 focus_a;
uniform vec4 focus_b;
varying float opacity;

void vertex() {
	mat4 mv = MODELVIEW_MATRIX;
	mv[0].xyz = vec3(length(mv[0].xyz),0.0,0.0);
	mv[1].xyz = vec3(0.0,length(mv[1].xyz),0.0);
	MODELVIEW_MATRIX = mv;
	vec4 focus = focus_a;
	if (eye_b.w > 0.0 && distance(CAMERA_POSITION_WORLD,eye_b.xyz) < distance(CAMERA_POSITION_WORLD,eye_a)) {
		focus = focus_b;
	}
	opacity = 1.0;
	if (focus.w > 0.0) {
		vec3 aim = (VIEW_MATRIX*focus).xyz;
		if (aim.z < -0.1 && mv[3].z < -0.1) {
			// Work in the badge plane, including its radius. Leave the
			// pickup ring, beacon, navigation and availability untouched.
			float gap = length(mv[3].xy - aim.xy * (mv[3].z / aim.z));
			float radius = length(VERTEX.xy)*mv[0].x;
			float margin = radius + 0.038 * -mv[3].z;
			opacity = mix(0.14,1.0,smoothstep(0.62,1.44,gap/margin));
		}
	}
}

void fragment() {
	vec4 badge = texture(sheet,UV);
	ALBEDO = badge.rgb;
	ALPHA = badge.a * opacity;
}
