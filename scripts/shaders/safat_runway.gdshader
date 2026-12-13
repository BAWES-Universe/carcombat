shader_type spatial;
// Expansion joints and threshold markings all share one surface. Camera
// derivatives fade the small details instead of aliasing down the runway.
uniform sampler2D concrete : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grit : hint_normal, repeat_enable, filter_linear_mipmap;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float line(float d, float width, float aa) {
	return 1.0 - smoothstep(width, width + aa, abs(d));
}

void fragment() {
	vec2 p = world.xz;
	vec2 q = abs(p);
	float r = length(p);
	float aa = clamp(length(fwidth(p)) * 0.5, 0.009, 0.9);
	float fine = texture(concrete, p / 6.6).r;
	float coarse = texture(concrete, p / 24.21).r;
	float wind = texture(concrete, p * vec2(0.018, 0.071)).r;
	float grit_mask = smoothstep(0.34, 0.56, fine + coarse * 0.6);
	vec3 c = vec3(0.61,0.59,0.55);
	float dirt = smoothstep(137.0,198.0,r + 39.0 * (wind - 0.35));
	vec2 tile = vec2(7.25, 5.75);
	vec2 seam = abs(fract(p / tile + 0.5) - 0.5) * tile;
	c *= 1.0 - 0.42 * line(min(seam.x,seam.y),0.021,aa) * (1.0 - smoothstep(0.03,0.23,aa));
	float is_low = step(world.y, 0.4);
	float runway = (1.0 - smoothstep(15.5,15.5+aa,q.x)) * is_low;
	float ring = abs(r - 150.0);
	float taxi = min(min(abs(p.y - 11.0), abs(p.y + 105.0)), ring);
	runway *= 1.0-smoothstep(220.0,290.0,r);
	taxi += max(0.0,r-220.0);
	float tarmac = max(runway, line(taxi,7.3,aa));
	c = mix(mix(c, vec3(0.86,0.63,0.35),dirt), vec3(0.31,0.34,0.38), tarmac);
	float broad_track = smoothstep(0.1,0.95,wind);
	float rubber = line(q.x-5.5,1.1,1.25) + line(q.x-3.3,0.3,0.9);
	// Overlapping tyre marks can subtract more than the road colour.
	// Negative inputs to the fractional pow below produce NaNs that
	// Forward+ bloom spreads over the target and the entire shot.
	c *= max(0.08, 1.0 - rubber * (0.42 + broad_track) * runway * abs(sin(p.y * 0.023)));
	float dashes = line(q.x,0.24,aa)*step(0.38,fract((p.y+4.3)/13.0))*step(q.y,125.0);
	float piano = step(142.0,q.y)*step(q.y,159.0)*step(1.0,q.x)*step(q.x,13.0)*step(0.31,fract(q.x*0.46));
	float touchdown = line(q.x-7.3,1.32,aa)*step(89.0,q.y)*step(q.y,105.0);
	float edge = max(line(q.x-14.4,0.33,aa),line(q.x-13.71,0.064,aa));
	float white = max(max(dashes,edge),max(touchdown,piano)) * runway;
	float yellow = max(max(line(taxi,0.14,aa),line(taxi-6.76,0.068,aa)),line(taxi-6.3,0.12,aa));
	yellow *= (1.0-runway);
	// Numbered jet stand, dashed inner service rectangle, ground guide
	// lines and the dark swept tyre arcs at each taxiway intersection.
	vec2 stand = abs(p-vec2(84.0,61.0));
	float box_edge = max(stand.x-44.0, stand.y-41.0);
	float loading = line(box_edge,0.22,aa);
	float hold = line(p.y+29.0,0.85,aa)*step(22.0,q.x)*step(q.x,54.0);
	float taxi_lane = abs(q.x-39.0);
	yellow = max(yellow, line(taxi_lane-6.9,0.15,aa)*step(-84.0,p.y)*step(p.y,14.0));
	yellow = max(yellow, line(stand.x,0.17,aa)*step(7.0,p.y)*step(p.y,62.0));
	vec2 hub = vec2(q.x-23.0,p.y-31.0);
	float track = length(hub);
	float soot = max(line(abs(track-19.0)-0.9,0.19,aa),line(abs(track-21.0)-0.91,0.21,aa));
	c *= 1.0 - 0.4*soot * smoothstep(-2.0,13.0,hub.x-hub.y) * grit_mask;
	c = mix(c,vec3(0.98,0.93,0.80),white*grit_mask);
	c = mix(c,vec3(1.0,0.72,0.05),yellow*grit_mask);
	c = mix(c,vec3(0.95,0.22,0.06),loading*grit_mask);
	c = mix(c,mix(vec3(0.1),vec3(1.0,0.66,0.11),step(0.5,fract((p.x+p.y)*0.46))),hold*grit_mask);
	c = mix(c,vec3(0.94,0.74,0.51),smoothstep(0.51,0.68,wind)*dirt);
	float damp = smoothstep(0.42,0.63,coarse + wind*0.21);
	if (!OUTPUT_IS_SRGB) c=pow(c, vec3(1.95));
	ALBEDO = c * (0.18 + 1.15*fine + 0.74*coarse) * (1.0-0.31*damp);
	ROUGHNESS = 0.83 - 0.53*damp;
	METALLIC = 0.1;
	vec2 n = texture(grit,p / 6.6).rg - 0.5;
	NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX) * vec3(n.x,0,n.y)*0.62);
}
