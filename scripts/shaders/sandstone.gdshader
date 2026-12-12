shader_type spatial;

// Long bedding planes cut through the whole outcrop. A second orthogonal
// projection keeps eroded channels visible when rounding the side of a mesa.
uniform sampler2D weather : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D detail : hint_normal, repeat_enable, filter_linear_mipmap;
uniform vec3 iron : source_color = vec3(0.66,0.30,0.195);
uniform vec3 clay : source_color = vec3(0.85,0.52,0.34);
uniform vec3 cap : source_color = vec3(0.9,0.68,0.50);
varying vec3 world;
varying vec3 normal_world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	normal_world = NORMAL;
}

void fragment(){
	vec2 st = world.xz * 0.07;
	float w = smoothstep(0.33,0.83,abs(normal_world.z));
	vec2 u = world.zy * vec2(0.09,0.15);
	vec2 v = world.xy * vec2(0.09,0.15);
	float cuts = mix(texture(weather,u).r,texture(weather,v).r,w);
	float flakes = texture(weather,st).r;
	float y = world.y+sin(world.x*0.07)*0.58+sin(world.z*0.21)*0.18+cuts*0.34;
	float striation = 0.5+0.5*sin(y*1.27+sin(y*4.5)*0.25+flakes*3.0);
	float vein = smoothstep(0.85,0.97,0.5+0.5*cos(y*0.7));
	vec3 base = mix(iron,clay,0.68*striation);
	base = mix(base,cap,0.7*vein+0.5*smoothstep(0.52,0.96,normal_world.y));
	base *= (0.63+cuts*0.84+flakes*0.44) * (0.94+0.06*sin(11.3*y));
	base *= 0.35 + 0.65*COLOR.r;
	base *= 0.65+0.35*smoothstep(0.0,3.8,world.y);
	// Compatibility supplies sRGB samples. Remap the same colour scale as the
	// linear pipeline before applying the dark iron stain.
	if (OUTPUT_IS_SRGB) {
		base *= vec3(0.25,0.13,0.092);
	}
	ALBEDO = base * (0.27+1.07*cuts);
	ROUGHNESS = 0.96;
	vec2 bump = mix(texture(detail,u).xy, texture(detail,v).xy,w)-0.5;
	NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX) * vec3(bump.x*w,bump.y,bump.x*(1.0-w))*0.74);
}
