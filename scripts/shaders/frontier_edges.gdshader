shader_type canvas_item;
render_mode unshaded, blend_disabled;
// Compatibility has no native screen-space AA. Thin palm cards and fences
// have a bright or dark centre between two unlike gradients. Reconstruct
// coverage there and along jaggies without blurring smooth sand or sky.
uniform sampler2D scene : hint_screen_texture, filter_linear, repeat_disable;

float value(vec3 rgb) { return dot(rgb, vec3(.25,.625,.125)); }

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE;
	vec2 uv = SCREEN_UV;
	vec3 mid = textureLod(scene,uv,0.).rgb;
	vec3 l = textureLod(scene,uv-vec2(px.x,0.),0.).rgb;
	vec3 r = textureLod(scene,uv+vec2(px.x,0.),0.).rgb;
	vec3 u = textureLod(scene,uv-vec2(0.,px.y),0.).rgb;
	vec3 d = textureLod(scene,uv+vec2(0.,px.y),0.).rgb;
	float c = value(mid);
	vec4 diff = vec4(value(l),value(r),value(u),value(d)) - c;
	vec4 contrast = abs(diff);
	float high = max(max(contrast.x, contrast.y),max(contrast.z, contrast.w));
	if (high > .044 + c*.06) {
		// The normal of the local luma edge gives its tangent. Follow that
		// tangent by ~1 px; curb the blend on isolated one-pixel highlights.
		vec2 norm = diff.yw - diff.xz;
		vec2 along = vec2(-norm.y,norm.x) * (1.12 / max(.02,max(abs(norm.x),abs(norm.y)))) * px;
		vec3 pair = (textureLod(scene,uv-along,0.).rgb + textureLod(scene,uv+along,0.).rgb) * .5;
		vec3 local = (l+r+u+d)*.25;
		float thin = smoothstep(.08,.44,abs(value(local)-c)/high);
		mid = mix(mid, mix(pair,local,.79*thin), .57*smoothstep(.05,.24,high));
	}
	COLOR = vec4(mid,1.);
}
