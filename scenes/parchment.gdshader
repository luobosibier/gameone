shader_type canvas_item;
render_mode unshaded;

float grain(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
float mottling(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(grain(cell),grain(cell + vec2(1.0, 0.0)),f.x),
		mix(grain(cell + vec2(0.0,1.0)), grain(cell + vec2(1.0)),f.x),f.y);
}
void fragment() {
	vec2 p = UV * vec2(696.,430.);
	vec2 margins = min(UV, 1.0 - UV) * vec2(696.,430.);
	float d = min(margins.x, margins.y);
	float edge = 1.5 * mottling(p * .31) + 2.5 * mottling(p * .08);
	float spots = mottling(p*.008) * .5 + mottling(p*.037) * .3 + mottling(p*.10) * .2;
	float shade = .18 * (spots - .45) + .052 * (grain(floor(p)) - .5);
	shade -= exp(-d * .045) * (.15 + .3 * spots) + .14 * exp(-d * .35);
	shade -= smoothstep(.65,.84,spots) * .09;
	vec3 paper = vec3(.952,.873,.704) + shade * vec3(.81,1.04,1.25);
	COLOR = vec4(paper,smoothstep(edge,edge+1.,d));
}