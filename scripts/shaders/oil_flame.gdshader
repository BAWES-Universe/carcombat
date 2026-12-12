shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

// Two scrolling octaves of a seamless noise tile carve the hot jet and rising soot.
// Keep the column upright and rotate its ribbon about the burner, even for elevated views.
uniform sampler2D turbulence : repeat_enable, filter_linear_mipmap;
uniform float phase = 0.0;
uniform float soot = 1.0;

void vertex(){
	vec3 camera = INV_VIEW_MATRIX[3].xyz - MODEL_MATRIX[3].xyz;
	vec3 side = normalize(vec3(camera.z,0.0,-camera.x) + vec3(0.0001,0.0,0.0));
	VERTEX = side * VERTEX.x + vec3(0.0,VERTEX.y,0.0);
}

void fragment(){
	vec2 p = vec2(UV.x*2.0-1.0,1.0-UV.y);
	float time = TIME + phase;
	float large = texture(turbulence, vec2(p.x,p.y*2.4 - time*0.38)).r;
	float small = texture(turbulence, vec2(p.x*2.3+large*0.18,p.y*5.5 - time*0.84)).r;
	float cloud = mix(large,small,0.38);
	float drift = sin(p.y*9.0 + time*1.6)*0.08;
	float span = abs(p.x - (cloud - 0.5)*0.55 - p.y*(0.37 + drift));
	float plume = (1.0 - smoothstep(0.35,0.95,p.y)) * smoothstep(0.1,0.26,p.y);
	float dark = plume * soot * smoothstep(-0.09,0.19,cloud*0.52+p.y*0.26-span-0.09);
	float heat = 1.0 - span*2.9 - p.y*3.15 + (cloud-0.5)*1.16;
	vec3 fire = mix(vec3(1.6,0.07,0.009),vec3(3.0,0.72,0.035),smoothstep(0.06,0.49,heat));
	fire = mix(fire, vec3(5.0,3.8,0.85),smoothstep(0.46,0.76,heat));
	ALBEDO = mix(vec3(0.102,0.078,0.062)*large,fire,smoothstep(-0.07,0.1,heat));
	ALPHA = max(dark*0.87, smoothstep(-0.09,0.08,heat)) * smoothstep(0.0,0.018,p.y);
}
