shader_type spatial;

// Container yard markings in metres. North/south lanes guide both jump
// approaches and the dashed crossing carries through both sheds.
uniform sampler2D aggregate : repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D rough_normal : hint_normal,repeat_enable,filter_linear_mipmap;
varying vec3 world;
void vertex(){
	world=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}
float line(float x,float r,float aa){
	return 1.0-smoothstep(r,r+aa,abs(x));
}
void fragment(){
	vec2 p=world.xz;
	vec2 q=abs(p);
	float u=abs(p.x-(p.x<0.0?-56.0:47.0));
	float aa=clamp(length(fwidth(p))*0.5,0.007,0.44);
	float pits=texture(aggregate,p/8.25).x;
	float broad=texture(aggregate,p/27.1).x;
	float salt=smoothstep(0.24,0.56,pits+broad*0.62);
	float wet=smoothstep(0.44,0.57,broad+pits*0.22);
	float road=min(q.y,u);
	float bay=abs(fract((p.y+5.2)/10.4)-0.5)*10.4;
	float outer=abs(length(p)-87.0);
	float lane=min(outer,road);
	float wear=1.0-smoothstep(1.2,3.5,abs(lane-2.8));
	float inner=1.0-smoothstep(6.7,6.72+aa,lane);
	vec3 base=mix(vec3(0.59,0.54,0.47),vec3(0.345,0.375,0.39),inner);
	base*=1.0-0.23*wear;
	vec2 tile=abs(fract(p/vec2(7.7,5.2)+0.5)-0.5)*vec2(7.7,5.2);
	base*=1.0-0.34*line(min(tile.x,tile.y),0.016,aa)*(1.0-smoothstep(0.025,0.17,aa))*(1.0-inner);
	float yellow=max(line(lane-6.4,0.17,aa),line(lane-6.0,0.052,aa));
	float white=line(lane,0.12,aa)*smoothstep(0.4,0.45,fract((p.x+p.y+0.1)*0.14));
	float danger=line(q.x-29.0,1.0,aa)*step(q.y,24.0);
	float stop=step(0.5,fract((p.x+p.y)*0.64));
	base=mix(base,mix(vec3(0.06),vec3(1.0,0.69,0.09),stop),danger*salt);
	float bays=(1.0-inner)*line(bay,0.055,aa)*step(70.0,q.x);
	base=mix(base,vec3(1.0,0.70,0.14),yellow*salt);
	base=mix(base,vec3(0.93,0.91,0.80),max(white,bays)*salt);
	float dash=step(0.82,fract((q.y-u*0.63)/6.9))*step(33.0,q.y)*step(q.y,76.0)*step(u,4.0);
	base=mix(base,vec3(0.18,0.82,0.76),dash*salt);
	// Worn quay loading zones and swept tire marks on the two large
	// concrete pads between ramps. World coordinates keep seams aligned.
	vec2 pad = q-vec2(19.0,40.0);
	float outline = max(abs(pad.x)-9.0,abs(pad.y)-11.0);
	float extent = max(q.x-13.0,abs(p.y-12.0)-2.85);
	float stripe = step(0.5,fract((p.x-p.y)*0.41));
	float hazard = line(extent,0.42,aa)*step(world.y,0.4);
	base=mix(base,mix(vec3(0.06),vec3(1.0,0.66,0.09),stripe),hazard*salt);
	float frame = max(line(outline,0.10,aa),step(outline,0.0)*line(pad.y,0.08,aa));
	base=mix(base,vec3(0.88,0.53,0.15),frame*salt);
	float track = length(pad+vec2(0.0,sign(p.y)*4.0));
	float tire = line(abs(track-13.0)-0.87,0.21,aa);
	float drift = line(abs(track-14.0)-1.1,0.11,aa);
	float soot = max(tire,drift)*smoothstep(-7.0,10.0,pad.y+pad.x*sign(p.x));
	base*=1.0-0.37*soot*salt;
	if(!OUTPUT_IS_SRGB){base=pow(base,vec3(1.9));}
	ALBEDO=base*(0.11+1.35*pits+0.75*broad)*(1.0-0.31*wet);
	ROUGHNESS=0.88-0.51*wet;
	METALLIC=0.08+0.06*wet;
	vec2 grit=texture(rough_normal,p/7.6).xy-0.5;
	NORMAL=normalize(NORMAL+mat3(VIEW_MATRIX)*vec3(grit.x,0.0,grit.y)*0.52);
}
