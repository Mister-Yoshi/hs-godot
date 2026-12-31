shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, diffuse_burley;
// Bladeren, naalden en gras: kaartjes met een uitgeknipt plaatje, zacht licht door het blad, lichte wind.
uniform sampler2D blad : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 kleur_a : source_color = vec3(0.16, 0.27, 0.07);
uniform vec3 kleur_b : source_color = vec3(0.30, 0.38, 0.10);
uniform float wind = 0.10;
uniform float doorlicht = 0.45;
uniform bool gras = false;
varying float tint;
varying float hoog;

float h1(vec2 q) { return fract(sin(dot(q, vec2(127.1, 311.7))) * 43758.5453); }

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	tint = h1(floor(o.xz * 7.0)) * 0.7 + COLOR.r * 0.3;
	hoog = COLOR.g;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * 1.3 + w.x * 0.13 + w.z * 0.17;
	float s = (sin(t) + 0.5 * sin(t * 2.7 + w.y)) * wind * COLOR.g;
	VERTEX.x += s;
	VERTEX.z += s * 0.6;
}

void fragment() {
	vec4 b = texture(blad, UV);
	// verderop worden de mipmaps doorzichtiger: alfa iets ophogen, anders worden bomen in de verte kaal
	vec2 px = fwidth(UV) * vec2(textureSize(blad, 0));
	ALPHA = clamp(b.a * (1.0 + 0.35 * max(0.0, log2(max(px.x, px.y)))), 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	vec3 c = mix(kleur_a, kleur_b, tint) * (0.55 + 0.75 * b.r);
	if (gras) c *= mix(0.45, 1.15, hoog);
	ALBEDO = c;
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
	BACKLIGHT = c * doorlicht;
	if (!FRONT_FACING) NORMAL = -NORMAL; // de normaal wijst altijd uit de kroon, ook op de achterkant van een kaartje
}
