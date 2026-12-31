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
	vec3 snow = mix(vec3(0.66, 0.74, 0.86), vec3(0.84, 0.88, 0.92), macro);
	// Batch 6: vertex-colour alpha is the slope-rock factor. Rock gets
	// coarse grain + full roughness and no sparkle/SSS, so cut banks,
	// quarry benches and steep faces read as stone, not dirty snow.
	float rock = COLOR.a;
	float grain = noise(world_pos.xz * 0.33) * 0.6 + noise(world_pos.xz * 1.35) * 0.4;
	vec3 snow_albedo = COLOR.rgb * snow / vec3(0.82, 0.86, 0.90);
	vec3 rock_albedo = COLOR.rgb * (0.55 + grain * 0.60);
	ALBEDO = mix(snow_albedo, rock_albedo, rock);
	ROUGHNESS = mix(0.80 - macro * 0.18, 0.94, rock);
	SPECULAR = mix(0.32, 0.18, rock);
	float dist = length(VERTEX);
	vec2 cell = floor(world_pos.xz * 14.0);
	float glint = step(0.985, hash12(cell)) * smoothstep(65.0, 18.0, dist);
	EMISSION = vec3(1.0, 0.98, 0.94) * glint * 0.45 * (1.0 - rock);
	// 9.2 Normal maps: anisotropic sastrugi wind ridges, two scales.
	vec2 wind = vec2(0.83, 0.55);
	vec2 across = vec2(-wind.y, wind.x);
	float ridge1 = noise(vec2(dot(world_pos.xz, wind) * 0.35, dot(world_pos.xz, across) * 2.6));
	float ridge2 = noise(vec2(dot(world_pos.xz, wind) * 1.4, dot(world_pos.xz, across) * 7.0));
	float ridge = ridge1 * 0.65 + ridge2 * 0.35;
	float fade = smoothstep(180.0, 35.0, dist);
	vec3 perturb = (TANGENT * (ridge - 0.5) * mix(0.55, 0.9, rock) + BINORMAL * (mix(macro, grain, rock) - 0.5) * 0.35) * fade;
	NORMAL = normalize(NORMAL + perturb);
	ROUGHNESS = clamp(ROUGHNESS - (ridge - 0.5) * 0.22 * fade, 0.45, 0.95);
	// 9.8 Subsurface scattering: cyan fresnel translucency on drift crests.
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.6);
	vec3 sun_dir = normalize(vec3(-0.45, 0.62, -0.64));
	float backlit = clamp(dot(-VIEW, sun_dir), 0.0, 1.0);
	backlit = pow(backlit, 3.0);
	float crest = smoothstep(0.55, 0.9, ridge) * fade;
	EMISSION += vec3(0.45, 0.72, 0.82) * (fresnel * 0.10 + backlit * crest * 0.16) * (1.0 - rock);
}
