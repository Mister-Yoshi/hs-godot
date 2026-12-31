shader_type spatial;
// Ballast en grind: losse stenen (cellen) in wereldmaten; verderop een effen gemiddelde, dus geen geflikker.
uniform vec3 kleur : source_color = vec3(0.40, 0.37, 0.34);
uniform float maat = 0.075;
uniform float roest = 0.0;
varying vec3 w;
varying vec3 nw;

vec2 h2(vec2 q) { return fract(sin(vec2(dot(q, vec2(127.1, 311.7)), dot(q, vec2(269.5, 183.3)))) * 43758.5453); }
float n2(vec2 q) { vec2 i = floor(q), f = fract(q); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i).x, h2(i + vec2(1, 0)).x, f.x), mix(h2(i + vec2(0, 1)).x, h2(i + vec2(1, 1)).x, f.x), f.y); }

void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	vec2 q = w.xz / maat;
	float ver = clamp(1.4 - length(fwidth(q)) * 1.1, 0.0, 1.0);
	float toon = 0.5;
	if (ver > 0.0) {
		vec2 i = floor(q), f = fract(q);
		float d1 = 9.0, d2 = 9.0; vec2 wie = vec2(0.0);
		for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y)); vec2 o = h2(i + g); float d = length(g + o - f);
			if (d < d1) { d2 = d1; d1 = d; wie = i + g; } else if (d < d2) d2 = d;
		}
		toon = mix(0.5, (0.15 + 0.95 * h2(wie + 5.0).x) * smoothstep(0.0, 0.22, d2 - d1), ver);
	}
	float vlek = n2(w.xz * 0.35) * 0.6 + n2(w.xz * 1.7) * 0.4;
	vec3 c = kleur * (0.55 + 0.9 * toon) * (0.82 + 0.36 * vlek);
	ALBEDO = mix(c, c * vec3(1.15, 0.86, 0.66), roest * vlek);
	ROUGHNESS = 0.95;
	SPECULAR = 0.25;
}
