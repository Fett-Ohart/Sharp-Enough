// Deliberately expensive surface so the demo can push the GPU around.
// "work" sets how many noise layers each pixel computes.
shader_type spatial;

uniform int work : hint_range(0, 400) = 20;
uniform vec3 tint : source_color = vec3(0.9, 0.55, 0.3);

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x),
			mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x),
			mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void fragment() {
	vec3 p = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz * 2.0;
	float n = 0.0;
	float amp = 0.5;
	for (int i = 0; i < work; i++) {
		n += noise(p + float(i) * 0.013) * amp;
		amp = max(amp * 0.97, 0.002);
	}
	float stripes = 0.5 + 0.5 * sin(p.y * 6.0 + n * 3.0);
	ALBEDO = mix(tint * 0.55, tint, stripes);
	ROUGHNESS = 0.35 + 0.3 * fract(n);
	METALLIC = 0.2;
}
