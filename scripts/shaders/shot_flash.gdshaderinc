// The same white-yellow pinprick and six rays at ignition and contact.
vec4 shot_flash(vec2 p, vec3 tint, float phase) {
	float r = length(p);
	float a = atan(p.y,p.x) + phase * 6.28;
	float cut = abs(sin(3.0 * a));
	float star = exp2(-r * (4.0 + 28.0 * cut));
	float streak = exp2(-abs(p.y) * 73.0 - abs(p.x) * 2.5);
	float glow = exp2(-r * 5.0) + star + streak * 0.68;
	float flame = exp2(-r * 12.0) + star * 0.52;
	vec3 rgb = tint * (1.7 * glow + 0.9 * flame) + vec3(1.8 * flame);
	return vec4(rgb, 1.0 - smoothstep(0.77, 1.0, r));
}
