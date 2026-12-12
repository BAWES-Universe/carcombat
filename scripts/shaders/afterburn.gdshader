shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, skip_vertex_transform;

// One surface, two engine ports. UV2 holds the side and strip number.
// Wake samples are in world space, so slides, pitch and flips leave curved tracks.
uniform vec3 center[12];
uniform vec3 across[12];
uniform vec2 outlet = vec2(-0.2,2.5);
uniform float spacing = 0.45;
uniform float boost = 0.0;
uniform float drift = 0.0;
uniform float charge = 0.0;
uniform float surge = 0.0;
uniform float fast = 0.0;
uniform float tail = 0.0;
varying float gain;
varying float cold;

const vec3 ICE = vec3(0.012, 0.91, 1.0);
const vec3 BLUE = vec3(0.005, 0.15, 1.0);
const vec3 GOLD = vec3(1.0, 0.43, 0.018);
const vec3 COAL = vec3(0.94, 0.037, 0.002);

void vertex() {
	float side = UV2.x;
	float layer = UV2.y;
	float u = UV.x*2.0-1.0;
	float t = UV.y;
	float pulse = sin(TIME*42.0+side*2.0)*0.05;
	vec3 pos = vec3(side*spacing, outlet);
	vec3 eye = vec3(0.0);
	float width = 0.0;
	vec3 tangent = vec3(0.0, 0.0, 1.0);
	gain = 0.0;
	cold = boost;
	if (layer < 0.5) {
		// Start exactly at the GLB ports, then flare into a pair of shock-cell jets.
		float flame = boost + surge*0.35 + pulse*boost;
		float sway = sin(t*15.0 - TIME*34.0 + side)*t;
		pos.z += (0.32+flame*(2.35+1.25*fast)+charge*1.2+drift*0.48)*t;
		pos.x += side*t*t*0.18 + sway*0.042*flame;
		pos.y += t*0.05 + t*sway*0.05*flame;
		eye = (MODELVIEW_MATRIX*vec4(pos,1.0)).xyz;
		tangent = MODELVIEW_MATRIX[2].xyz;
		width = (0.19 + 0.33*flame + 0.17*charge)*(0.45+smoothstep(0.0,0.16,t)*0.55);
		gain = max(boost, max(charge, drift*0.78));
	} else if (layer < 1.5) {
		// Late exhaust follows the car's path. Move it out to the rear tyres on a slide.
		int i = int(t*11.0+0.5);
		int a = max(i-1,0);
		int b = min(i+1,11);
		vec3 trail = center[i]+across[i]*side;
		vec3 slope = center[b]-center[a]+(across[b]-across[a])*side;
		eye = (VIEW_MATRIX*vec4(trail,1.0)).xyz;
		tangent = mat3(VIEW_MATRIX)*slope;
		width = (0.15+0.19*boost+0.09*drift)*(1.0-0.60*t);
		gain = tail;
		cold = max(boost,1.0-smoothstep(0.0,0.23,drift));
	} else if (layer < 2.5) {
		eye = (MODELVIEW_MATRIX*vec4(pos,1.0)).xyz;
		eye.xy += vec2(u*1.4,t*2.0-1.0)*(0.36+0.4*boost+charge*0.45+surge*0.4);
		gain = max(max(boost, drift*0.82), charge);
	} else {
		// Stripped embers. Staggered per port and wrapped without a particle system.
		float seed = layer*0.618+side*0.17;
		float r = fract(seed);
		float age = fract(seed*11.24+TIME*(2.2+1.6*r));
		float ground = drift*(1.0-boost);
		pos.x += side*(0.62*ground+age*(0.2+r*1.4));
		pos.y += ground*(-0.25)+age*(0.44+0.66*sin(seed*8.0));
		pos.z += (age + t*0.08)*(1.8+boost*3.8+1.4*r) - ground*0.85;
		eye = (MODELVIEW_MATRIX*vec4(pos,1.0)).xyz;
		tangent = mat3(MODELVIEW_MATRIX)*vec3(side*r*0.31,0.08,1.0);
		width = (0.014+0.019*r);
		gain = (1.0-age*age)*max(max(drift,boost),charge);
		cold *= step(0.24,r);
	}
	vec3 normal = cross(tangent,eye);
	eye += normal*(u*width/max(0.0001,length(normal)));
	// Never fill the driver's view when the chase camera retracts against a wall.
	gain *= smoothstep(0.65,2.4,-eye.z);
	VERTEX = eye;
}

void fragment() {
	float layer = UV2.y;
	float x = abs(UV.x*2.0-1.0);
	float t = UV.y;
	vec3 warm = mix(GOLD,ICE,cold);
	vec3 rim = mix(COAL,BLUE,cold);
	float alpha = gain;
	vec3 tint;
	if (layer < 0.5) {
		float waves = sin(t*32.0 - 2.0*TIME);
		float turbulence = sin(t*58.0+UV2.x*4.0-TIME*37.0);
		float radius = x*(1.2-0.21*waves+0.1*turbulence)/max(0.03,1.0-t*t);
		float core = 1.0-smoothstep(0.0,0.28,radius);
		tint = mix(rim,warm,1.0-smoothstep(0.18,0.76,radius));
		tint = mix(tint,vec3(1.0),core*(1.0-t));
		tint *= 1.05+2.9*core+surge;
		alpha *= (1.0-smoothstep(0.37,1.14,radius))*(1.0-smoothstep(0.48,1.0,t));
	} else if (layer < 1.5) {
		float strand = 1.0-smoothstep(0.0,0.23,x);
		float edge = 1.0-smoothstep(0.0,0.12,abs(x-0.61));
		tint = mix(rim,warm,0.29+strand*0.71+edge*0.49)*(1.1+strand);
		alpha *= (0.94-t*0.83)*(strand+edge*0.7+0.33*(1.0-x))*(1.0-smoothstep(0.7,1.0,t));
	} else if (layer < 2.5) {
		float r = length(vec2(x,t*2.0-1.0));
		tint = mix(warm,vec3(1.0),1.0-smoothstep(0.02,0.26,r))*2.7;
		alpha *= pow(max(0.0,1.0-r),3.0);
	} else {
		tint = warm*3.0;
		alpha *= (1.0-x)*(1.0-t);
	}
	ALBEDO = tint;
	ALPHA = clamp(alpha,0.0,1.0);
}
