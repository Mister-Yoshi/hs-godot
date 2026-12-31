shader_type spatial;
// Perron: betontegels van 60 × 60 cm met voegen en vlekken.
varying vec3 w;
varying vec3 nw;
float h1(vec2 q) { return fract(sin(dot(q, vec2(127.1, 311.7))) * 43758.5453); }
float n2(vec2 q) { vec2 i = floor(q), f = fract(q); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h1(i), h1(i + vec2(1, 0)), f.x), mix(h1(i + vec2(0, 1)), h1(i + vec2(1, 1)), f.x), f.y); }
void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; nw = NORMAL; }
void fragment() {
	bool boven = nw.y > 0.5;
	vec2 q = (boven ? w.xz : vec2(w.x * 0.3, w.y + 0.33)) / 0.6;
	float ver = clamp(1.3 - length(fwidth(q)) * 1.6, 0.0, 1.0);
	vec2 f = min(fract(q), 1.0 - fract(q));
	float voeg = smoothstep(0.0, 0.035, min(f.x, f.y));
	float toon = 0.9 + 0.2 * h1(floor(q));
	vec3 c = vec3(0.47, 0.46, 0.44) * mix(1.0, toon * mix(0.62, 1.0, voeg), ver);
	ALBEDO = c * (0.84 + 0.3 * (n2(w.xz * 0.5) * 0.6 + n2(w.xz * 2.6) * 0.4));
	ROUGHNESS = 0.9;
}
