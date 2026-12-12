shader_type spatial;

// The skyline shares one mesh and draw. The pane pattern is in building-relative metres.
varying vec2 glazing;
varying float wall;
varying float office_id;
void vertex() {
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	glazing = vec2(abs(NORMAL.x) > 0.5 ? VERTEX.z * size.z : VERTEX.x * size.x, VERTEX.y * size.y);
	wall = 1.0 - abs(NORMAL.y);
	office_id = MODEL_MATRIX[3].x;
}

float rand(vec2 p) { return fract(52.982*fract(dot(p,vec2(0.0671,0.00583)))); }
void fragment() {
	vec2 window = glazing/vec2(2.05,2.95);
	vec2 cell = floor(window);
	vec2 local = abs(fract(window)-0.5);
	float pane = (1.0-smoothstep(0.396,0.49,local.x))*(1.0-smoothstep(0.297,0.40,local.y))*wall;
	float light = rand(cell+office_id);
	float occupancy = step(0.76,light+0.15*rand(vec2(cell.y,office_id)));
	vec3 tint = COLOR.rgb;
	if (!OUTPUT_IS_SRGB) { tint = pow(tint,vec3(2.2)); }
	ALBEDO = tint * mix(1.0,0.23+0.4*light,pane);
	EMISSION = pane*occupancy * mix(vec3(1.0,0.51,0.19),vec3(0.41,0.74,0.91),step(0.91,light));
	ROUGHNESS = 0.61 - pane*0.39;
	METALLIC = 0.11 + pane*0.59;
}
