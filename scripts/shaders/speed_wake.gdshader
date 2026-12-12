shader_type canvas_item;
render_mode unshaded;

// All streaks in one draw. Only the narrow ribbons are rasterised.
uniform vec2 extent;
uniform vec2 vanishing;
uniform float elapsed;
uniform float strength;
uniform float flash;
varying float weight;
varying vec3 tint;

void vertex() {
	float seed = INSTANCE_CUSTOM.z;
	float age = fract(elapsed*(0.79+0.46*seed)+INSTANCE_CUSTOM.w);
	vec2 origin = extent*vanishing;
	vec2 axis = extent*INSTANCE_CUSTOM.xy-origin;
	vec2 side = normalize(vec2(-axis.y,axis.x));
	float travel = 0.60+age*age*0.77;
	float reach = 0.18+0.12*age;
	float scale = clamp(extent.y/720.0,0.82,2.0);
	float width = scale*(1.0+1.65*seed*seed);
	VERTEX = origin+axis*(travel-reach*(1.0-UV.x))+side*width*(2.0*UV.y-1.0);
	weight = strength*smoothstep(0.0,0.22,age)*(0.28+seed*0.41+flash*0.24);
	tint = mix(vec3(0.60,0.96,1.0),vec3(1.0,0.95,0.79),step(0.71,seed));
}

void fragment() {
	float x = UV.x;
	float y = abs(UV.y*2.0-1.0);
	float head = smoothstep(0.0,0.8,x)*(1.0-smoothstep(0.8,1.0,x));
	float shape = 1.0-smoothstep(0.0,0.65+head*0.35,y);
	COLOR = vec4(tint,head*shape*weight);
}
