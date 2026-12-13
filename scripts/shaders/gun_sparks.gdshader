shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, skip_vertex_transform;

#include "res://scripts/shaders/shot_flash.gdshaderinc"

uniform float age;
uniform vec4 ink : source_color;
uniform bool armor;
uniform bool muted;
varying float seed;
varying float life;

void vertex() {
	vec3 eye = MODELVIEW_MATRIX[3].xyz;
	vec3 axis = MODELVIEW_MATRIX[2].xyz;
	vec3 origin = MODEL_MATRIX[3].xyz + 0.16 * MODEL_MATRIX[2].xyz;
	seed = fract(dot(origin, vec3(0.819, 0.153, 0.331)));
	vec2 p = UV * 2.0 - 1.0;
	float id = UV2.x;
	life = 0.0;
	if (id < 0.5) {
		// Match the original 2.7 m quad and its 114 ms ease-in shrink.
		float t = min(1.0, age / 0.114);
		float width = 2.7 * (1.0 - 0.97 * t*t);
		eye += axis * 0.16;
		eye.xy += p * width * (muted ? 0.275 : 0.5);
	} else {
		// Seed by contact position, without consuming any simulation RNG.
		float h = fract(0.618034 * id + seed);
		float a = id * 2.39996 + seed * 6.283;
		float forward = 0.36 + h * 0.62;
		vec3 dir = vec3(vec2(cos(a),sin(a))*sqrt(1.0-forward*forward),forward);
		float speed = (6.0 + 10.0 * fract(id*0.372 + seed)) * (armor ? 1.0 : 0.64);
		vec3 velocity = mat3(MODELVIEW_MATRIX) * dir * speed;
		vec3 down = -VIEW_MATRIX[1].xyz;
		eye += velocity * (age - 0.5*age*age) + down * (6.0*age*age);
		life = min(1.0, age * (3.125 + h*1.7));
		// Short, cooling flecks aligned with their projected motion.
		vec2 v = (velocity * (1.0-age) + down * (12.0*age)).xy;
		vec2 tangent = v / max(0.001, length(v));
		vec2 side = vec2(-tangent.y, tangent.x);
		eye.xy += (p.x * side * 0.028 + p.y * tangent * min(0.38, length(v)*0.035)) * (1.0-0.8*life);
	}
	VERTEX = eye;
}

void fragment() {
	vec2 p = UV*2.0-1.0;
	if (UV2.x < 0.5) {
		vec4 flash = shot_flash(p, ink.rgb, seed);
		ALBEDO = flash.rgb;
		ALPHA = age < 0.114 ? flash.a * (muted ? 0.32 : 1.0) : 0.0;
	} else {
		ALBEDO = mix(vec3(1.0,1.0,0.85), ink.rgb, smoothstep(0.0,0.53,life));
		ALPHA = (1.0 - smoothstep(0.34,1.0,life)) * (1.0 - smoothstep(0.45,1.0,abs(p.y)));
	}
}
