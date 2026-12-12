shader_type spatial;

// Corrugations use box-local UVs. Different panels on each side, dark end
// doors, twist locks, lozenges, salt bloom and riveted sills at any distance.
uniform sampler2D wear : repeat_enable,filter_linear_mipmap;
varying vec3 n;
varying vec3 world;
varying float seed;
void vertex(){
	n=NORMAL;
	world=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	vec3 p=MODEL_MATRIX[3].xyz;
	seed=fract(dot(p,vec3(0.712,0.143,0.389)));
}
void fragment(){
	vec2 uv=UV;
	bool top=abs(n.y)>0.5;
	bool end=abs(n.x)>0.5;
	float count=end?8.0:32.0;
	float a=clamp(length(fwidth(uv))*count,0.0,1.0);
	vec2 w=top?world.xz:vec2(end?world.z:world.x,world.y);
	float noise=texture(wear,w/5.4+seed).r;
	float wet=texture(wear,w/16.5).r;
	float thin=abs(fract(uv.x*count)-0.5);
	float rib=smoothstep(0.21,0.29,thin)*(1.0-smoothstep(0.37,0.51,thin));
	vec2 d=min(uv,1.0-uv);
	float frame=1.0-step(0.04,min(d.x*(end?1.0:3.4),d.y));
	vec3 tint=COLOR.rgb;
	tint*=mix(1.0,0.84,frame);
	tint*=1.0-0.38*rib*(1.0-frame)*(1.0-a);
	if(end){
		float clasp=1.0-step(0.04,abs(fract(uv.x*4.0)-0.5));
		tint=mix(tint*0.77,vec3(0.83,0.85,0.82),clasp*(1.0-a));
	} else if(!top){
		vec2 l=uv-vec2(0.16+0.62*floor(seed*1.98),0.4);
		float stamp=step(abs(l.x*3.55)+abs(l.y),0.155);
		float lines=step(abs(l.y-0.25),0.05)*step(abs(l.x),0.059)*step(0.5,fract(l.x*104.0));
		tint=mix(tint,vec3(0.96,0.89,0.75),max(lines,stamp));
	}
	float peel=smoothstep(0.55,0.79,noise+wet*0.22+frame*0.09);
	tint=mix(tint,vec3(0.48,0.24,0.11),peel*0.72);
	if(!OUTPUT_IS_SRGB){tint=pow(tint,vec3(2.15));}
	ALBEDO=tint*(0.73+0.52*noise+0.29*wet)*(0.52+0.48*smoothstep(-0.1,1.1,world.y));
	EMISSION=tint*0.12;
	ROUGHNESS=0.37+0.42*noise;
	METALLIC=0.13;
}
