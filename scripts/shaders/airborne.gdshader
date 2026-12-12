shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, skip_vertex_transform;

uniform int kind;
uniform sampler2D shelter : filter_nearest, repeat_disable;
uniform float diameter;
uniform float force = 1.0;
uniform vec3 wind;
uniform vec3 tint : source_color;
uniform float radius;
varying float intensity;

// Wrap a stable world-space volume around the eye. Each view sees its own
// neighbourhood of the same field, including in couch multiplayer.
void vertex() {
	float hash = INSTANCE_CUSTOM.x;
	vec3 center = MODEL_MATRIX[3].xyz + wind * TIME;
	vec3 extents = vec3(radius, 13.0, radius);
	vec3 delta = mod(center - CAMERA_POSITION_WORLD + extents, extents*2.0) - extents;
	vec3 eye = (mat3(VIEW_MATRIX) * delta);
	float fade = 1.0-smoothstep(0.67, 1.0, max(length(delta.xz)/radius, abs(delta.y)/13.0));
	intensity = fade * smoothstep(1.0, 4.0, -eye.z) * (0.25 + hash*0.75);
	intensity *= force;
	float sz = 0.55 + 0.6*hash;
	if (kind == 1) {
		vec3 site = delta + CAMERA_POSITION_WORLD;
		float roof = textureLod(shelter, site.xz/diameter + 0.5, 0.0).x * 40.0;
		intensity *= smoothstep(roof - 0.05,roof + 0.2,site.y);
		eye += vec3(VERTEX.x*0.036,0.0,0.0) + mat3(VIEW_MATRIX) * wind * VERTEX.y * 0.029 * sz;
	} else {
		eye.y += 0.55*sin(TIME*1.6 + hash*52.0);
		eye.xy += VERTEX.xy*sz*(kind == 2 ? 0.066 : 0.045);
	}
	VERTEX = eye;
}

void fragment() {
	float l = length(UV*2.0-1.0);
	ALBEDO = tint * (kind == 2 ? 3.0 : 1.0);
	ALPHA = (1.0-smoothstep(0.05,1.0,l)) * intensity * (kind == 1 ? 0.54 : 0.77);
}
