shader_type spatial;
// Rail: blank gereden bovenkant, roestige zijkanten.
varying vec3 n0;
void vertex() { n0 = NORMAL; }
void fragment() {
	float top = step(0.5, n0.y);
	ALBEDO = mix(vec3(0.17, 0.085, 0.05), vec3(0.56, 0.56, 0.57), top);
	METALLIC = mix(0.1, 0.95, top);
	ROUGHNESS = mix(0.9, 0.28, top);
}
