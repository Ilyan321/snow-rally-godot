shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;
varying vec3 world_pos;
float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1, 0)), f.x), mix(hash12(i + vec2(0, 1)), hash12(i + vec2(1, 1)), f.x), f.y);
}
void vertex() { world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float macro = noise(world_pos.xz * 0.018) * 0.55 + noise(world_pos.xz * 0.11) * 0.45;
	vec3 snow = mix(vec3(0.76, 0.81, 0.87), vec3(0.90, 0.91, 0.90), macro);
	ALBEDO = COLOR.rgb * snow / vec3(0.82, 0.86, 0.90);
	ROUGHNESS = 0.88 - macro * 0.18;
	SPECULAR = 0.32;
	float dist = length(VERTEX);
	vec2 cell = floor(world_pos.xz * 14.0);
	float glint = step(0.985, hash12(cell)) * smoothstep(65.0, 18.0, dist);
	EMISSION = vec3(1.0, 0.98, 0.94) * glint * 0.45;
}
