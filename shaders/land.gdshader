shader_type spatial;
// De grond: berm langs het spoor, daarbuiten akkers en weilanden in kavels (zelfde raster als landschap.gd: KAVEL en DRAAI).
uniform vec2 kavel = vec2(230.0, 130.0);
uniform float draai = 0.14;
uniform bool langs = false;   // lange ritten: UV = plek langs de baan (x, -y), zodat het patroon meebuigt en blijft staan; COLOR.g = horizon
varying vec3 w;

float h1(vec2 q) { return fract(sin(dot(q, vec2(127.1, 311.7))) * 43758.5453); }
float n2(vec2 q) { vec2 i = floor(q), f = fract(q); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h1(i), h1(i + vec2(1, 0)), f.x), mix(h1(i + vec2(0, 1)), h1(i + vec2(1, 1)), f.x), f.y); }
float fbm(vec2 q) { return n2(q) * 0.5 + n2(q * 2.1 + 7.0) * 0.3 + n2(q * 4.3 + 3.0) * 0.2; }

void vertex() { w = langs ? vec3(UV.x, VERTEX.y, UV.y) : (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	vec2 q = w.xz;
	float ver = length(fwidth(q));
	vec3 gras = mix(vec3(0.10, 0.16, 0.045), vec3(0.23, 0.27, 0.09), fbm(q * 0.06));
	gras *= 0.8 + 0.4 * mix(0.5, n2(q * 3.0), clamp(1.0 - ver * 2.0, 0.0, 1.0));
	vec2 r = mat2(vec2(cos(draai), sin(draai)), vec2(-sin(draai), cos(draai))) * q / kavel;
	vec2 id = floor(r), f = fract(r);
	float k = h1(id + 3.7);
	vec3 veld = gras;
	float rij = 0.0;
	if (k > 0.80) { veld = vec3(0.24, 0.17, 0.11); rij = 1.0; }        // geploegd
	else if (k > 0.58) { veld = vec3(0.46, 0.37, 0.18); rij = 0.5; }   // stoppels
	else if (k > 0.40) { veld = vec3(0.15, 0.24, 0.06); rij = 0.7; }   // gewas
	else veld = gras * mix(vec3(0.85, 1.0, 0.8), vec3(1.25, 1.2, 0.95), h1(id));
	veld *= 0.8 + 0.4 * fbm(q * 0.03 + 11.0);
	float richting = k > 0.68 ? f.x * kavel.x : f.y * kavel.y;
	veld *= 1.0 - rij * 0.28 * (0.5 + 0.5 * sin(richting * 4.2)) * clamp(1.0 - ver * 1.6, 0.0, 1.0);
	vec2 rand = min(f, 1.0 - f) * kavel;
	veld = mix(gras * 0.75, veld, smoothstep(1.2, 3.0, min(rand.x, rand.y)));
	ALBEDO = mix(gras, veld, max(smoothstep(34.0, 40.0, abs(w.z) + 3.0 * n2(q * 0.05)) * COLOR.r, langs ? COLOR.g : 0.0));
	ROUGHNESS = 1.0;
	SPECULAR = 0.1;
}
