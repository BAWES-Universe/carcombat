shader_type sky;

// The sun is at ~60% of these Poly Haven panoramas. Pitch the horizon a
// little below the skyline, and compress the solar core before IBL filtering.
uniform sampler2D panorama : filter_linear, repeat_enable;
uniform float azimuth;
uniform float altitude;
uniform float source_height;
uniform vec3 tint;
uniform vec3 horizon;
uniform float haze;
uniform float power;
uniform float warmth;

void sky() {
	vec3 d = EYEDIR;
	float elev = asin(clamp(d.y, -1.0, 1.0));
	float u = atan(d.x, -d.z) - azimuth;
	float bend = (altitude - source_height) * (1.0 - smoothstep(0.0, 1.57, abs(elev - altitude)));
	vec2 uv = vec2(0.60 + u / TAU, 0.5 - max(0.003, elev - bend) / PI);
	vec3 c = textureLod(panorama, uv, 0.0).rgb * power * tint;
	vec3 sun = vec3(sin(azimuth)*cos(altitude), sin(altitude), -cos(azimuth)*cos(altitude));
	float r = length(d - sun);
	float scatter = exp(-4.5*r);
	c = c / (1.0 + 0.31 * c);
	c = mix(c, horizon, haze * (1.0 - smoothstep(-0.025, 0.25, d.y)));
	c += warmth * vec3(1.0,0.42,0.1) * (scatter + 0.9*exp(-20.0*r));
	c += warmth * vec3(5.5,3.8,1.8) * (1.0 - smoothstep(0.029,0.033,r));
	COLOR = mix(horizon * 0.18, c, smoothstep(-0.12, 0.005, d.y));
}
