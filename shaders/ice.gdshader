shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;

// Batch 11: frozen lake ice. One shader replaces the flat disc material
// plus 42 separate crack box meshes (-42 draw calls). Everything is
// world-space procedural: two-scale voronoi pressure cracks, wind-
// stretched snow patches, polished-ice roughness, fresnel sky sheen,
// and a snowy shoreline blend at the elliptical disc edge so the lake
// melts into the terrain dip instead of ending in a hard circle.
uniform vec2 lake_center = vec2(-370.0, 60.0);
uniform vec2 lake_radii = vec2(205.0, 250.0);
varying vec3 world_pos;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
vec2 hash22(vec2 p) {
	return vec2(hash12(p), hash12(p + vec2(17.17, 9.31)));
}
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1, 0)), f.x),
		mix(hash12(i + vec2(0, 1)), hash12(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) {
	return noise(p) * 0.55 + noise(p * 2.13) * 0.30 + noise(p * 4.71) * 0.15;
}
// Voronoi edge distance (F2 - F1): near zero on cell borders = cracks.
float voro_edge(vec2 p) {
	vec2 ip = floor(p);
	vec2 fp = fract(p);
	float f1 = 8.0;
	float f2 = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 o = hash22(ip + g);
			vec2 r = g + o - fp;
			float d = dot(r, r);
			if (d < f1) { f2 = f1; f1 = d; }
			else if (d < f2) { f2 = d; }
		}
	}
	return sqrt(f2) - sqrt(f1);
}
void vertex() { world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = world_pos.xz;
	float dist = length(VERTEX);
	// Elliptical shoreline factor: 0 centre, 1 at disc rim.
	vec2 e = (p - lake_center) / lake_radii;
	float shore = smoothstep(0.80, 0.995, length(e));

	// Base ice: deep blue-grey patches to pale cyan, macro variation so
	// the lake is not one flat colour from the road or the pass.
	float macro = fbm(p * 0.016);
	vec3 deep = vec3(0.16, 0.30, 0.42);
	vec3 pale = vec3(0.52, 0.68, 0.78);
	vec3 ice = mix(deep, pale, smoothstep(0.25, 0.80, macro));
	// Faint trapped-bubble speckle, near camera only.
	float bub = step(0.992, hash12(floor(p * 9.0))) * smoothstep(90.0, 25.0, dist);
	ice += vec3(0.10, 0.12, 0.12) * bub;

	// Pressure cracks: big plates + finer web. White frosted edge with
	// a darker wet core, fading with distance to avoid shimmer.
	float crack_fade = smoothstep(420.0, 140.0, dist);
	// Domain-warped so plates are irregular, not bathroom tiles.
	vec2 warp = (vec2(fbm(p * 0.028), fbm(p * 0.028 + vec2(7.3, 2.1))) - 0.5) * 26.0;
	float e1 = voro_edge((p + warp) * 0.034 + vec2(3.7, 8.1));
	float e2 = voro_edge((p + warp * 0.4) * 0.13 + vec2(11.3, 2.9));
	float frost = (1.0 - smoothstep(0.0, 0.055, e1)) * 0.70
		+ (1.0 - smoothstep(0.0, 0.045, e2)) * 0.35;
	frost = clamp(frost, 0.0, 1.0) * crack_fade;
	float core = (1.0 - smoothstep(0.0, 0.025, e1)) * crack_fade;
	ice = mix(ice, vec3(0.86, 0.92, 0.96), frost * 0.50);
	ice = mix(ice, vec3(0.08, 0.18, 0.28), core * 0.55);

	// Snow patches: wind-stretched fbm drifts lying on the ice, more
	// coverage near shore where wind drops its load.
	vec2 wind = vec2(0.83, 0.55);
	vec2 across = vec2(-wind.y, wind.x);
	vec2 sp = vec2(dot(p, wind) * 0.020, dot(p, across) * 0.075);
	float drift = fbm(sp + vec2(5.2, 1.4));
	float snow_mask = smoothstep(0.58, 0.72, drift + shore * 0.22);
	snow_mask = max(snow_mask, shore * smoothstep(0.35, 0.75, fbm(p * 0.05)));
	vec3 snow_col = vec3(0.84, 0.88, 0.93) * (0.92 + drift * 0.16);
	ALBEDO = mix(ice, snow_col, snow_mask);

	// Polished ice is glossy (sky reflection sells frozen), snow is
	// matte, frosted cracks sit between.
	ROUGHNESS = mix(mix(0.10, 0.22, macro), 0.85, snow_mask);
	ROUGHNESS = mix(ROUGHNESS, 0.45, frost * (1.0 - snow_mask));
	SPECULAR = mix(0.85, 0.30, snow_mask);

	// Fresnel sky sheen on bare ice at grazing angles.
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = vec3(0.45, 0.60, 0.72) * fresnel * 0.16 * (1.0 - snow_mask);

	// Slight bump from cracks/drifts near camera (view-space nudge;
	// cylinder top has no reliable tangent frame).
	float bump = (frost * 0.5 + (drift - 0.5) * snow_mask) * smoothstep(120.0, 30.0, dist);
	NORMAL = normalize(NORMAL + vec3(bump * 0.10, 0.0, bump * 0.06));
}
