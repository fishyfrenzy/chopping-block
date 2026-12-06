shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled;

// Barely-visible PSX shadowy silhouette with ordered 4x4 Bayer dither fade-in / fade-out
// so shadowy figures (seated faceless opponents & the ghostly Butcher Host) separate
// cleanly from pitch-black darkness with a soft moody rim catch and zero alpha-sorting glitches.

uniform vec4 albedo_color : source_color = vec4(0.018, 0.016, 0.018, 1.0);
uniform vec3 emission_color : source_color = vec3(0.0, 0.0, 0.0);
uniform float emission_energy : hint_range(0.0, 8.0) = 0.0;
uniform float fade_amount : hint_range(0.0, 1.0) = 1.0;
uniform float rim_strength : hint_range(0.0, 1.5) = 0.35;
uniform float rim_power : hint_range(0.8, 5.0) = 2.1;
uniform vec3 rim_color : source_color = vec3(0.42, 0.32, 0.24);

const float BAYER4X4[16] = float[16](
	 0.0 / 16.0,  8.0 / 16.0,  2.0 / 16.0, 10.0 / 16.0,
	12.0 / 16.0,  4.0 / 16.0, 14.0 / 16.0,  6.0 / 16.0,
	 3.0 / 16.0, 11.0 / 16.0,  1.0 / 16.0,  9.0 / 16.0,
	15.0 / 16.0,  7.0 / 16.0, 13.0 / 16.0,  5.0 / 16.0
);

void fragment() {
	if (fade_amount <= 0.005) {
		discard;
	}
	int px = int(mod(floor(FRAGCOORD.x), 4.0));
	int py = int(mod(floor(FRAGCOORD.y), 4.0));
	float threshold = BAYER4X4[py * 4 + px];
	if (fade_amount < 0.995 && fade_amount <= threshold) {
		discard;
	}

	float ndotv = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float rim = pow(1.0 - ndotv, rim_power) * rim_strength * fade_amount;

	ALBEDO = albedo_color.rgb;
	ROUGHNESS = 0.98;
	METALLIC = 0.0;
	SPECULAR = 0.0;
	EMISSION = emission_color * (emission_energy * fade_amount) + rim_color * rim;
}
