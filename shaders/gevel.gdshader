shader_type spatial;
// Gebouwen: gevel met verdiepingen en ramen, in echte meters; een paar ramen branden al (het is ochtend).
global uniform float nacht;
varying vec3 l;
varying vec3 nl;
varying float wie;
float h1(vec2 q) { return fract(sin(dot(q, vec2(127.1, 311.7))) * 43758.5453); }
void vertex() {
	vec3 s = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	l = (VERTEX + 0.5) * s;
	nl = NORMAL;
	wie = h1(floor(MODEL_MATRIX[3].xz));
}
void fragment() {
	vec3 muur = mix(vec3(0.52, 0.47, 0.42), vec3(0.62, 0.62, 0.61), fract(wie * 7.0));
	if (fract(wie * 13.0) > 0.7) muur = vec3(0.42, 0.25, 0.18);
	ROUGHNESS = 0.9;
	if (abs(nl.y) > 0.5) { ALBEDO = vec3(0.24, 0.24, 0.25); }
	else {
		vec2 q = vec2(abs(nl.x) > 0.5 ? l.z : l.x, l.y) / vec2(mix(2.4, 3.6, fract(wie * 3.0)), 3.3);
		vec2 f = fract(q);
		float ver = clamp(1.5 - length(fwidth(q)) * 1.5, 0.0, 1.0);
		float b = mix(0.18, 0.06, step(0.5, fract(wie * 5.0)));
		float raam = step(b, f.x) * step(f.x, 1.0 - b) * step(0.28, f.y) * step(f.y, 0.86) * step(1.0, q.y);
		raam = mix((1.0 - 2.0 * b) * 0.58, raam, ver);
		ALBEDO = mix(muur, vec3(0.07, 0.09, 0.12), raam);
		ROUGHNESS = mix(0.9, 0.12, raam);
		METALLIC = 0.35 * raam;
		float aan = step(mix(0.9, 0.55, nacht), h1(floor(q) + wie * 91.0));
		EMISSION = vec3(1.0, 0.72, 0.38) * raam * mix(aan * ver, mix(0.1, 0.42, nacht), 1.0 - ver) * mix(0.5, 1.3, nacht);
	}
}
