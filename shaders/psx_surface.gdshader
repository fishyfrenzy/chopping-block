shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled;

uniform vec4 albedo_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform sampler2D albedo_texture : source_color, filter_nearest, repeat_enable;
uniform bool use_texture = false;
uniform vec4 uv_rect = vec4(0.0, 0.0, 1.0, 1.0);
uniform float roughness_value : hint_range(0.0, 1.0) = 0.85;
uniform float metallic_value : hint_range(0.0, 1.0) = 0.0;
uniform vec3 emission_color : source_color = vec3(0.0, 0.0, 0.0);
uniform float emission_energy : hint_range(0.0, 16.0) = 0.0;

// PSX clip-space vertex snapping (subtle & crunchy)
uniform float jitter_strength : hint_range(0.0, 1.0) = 0.55;
uniform vec2 snap_resolution = vec2(320.0, 240.0);

// Hit-stop / clash flash feedback
uniform vec3 flash_color : source_color = vec3(1.0, 0.92, 0.85);
uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;

// Optional local +Z fade-out (used on Hand forearms so arms dissolve softly into darkness)
uniform float z_fade_start = 100.0;
uniform float z_fade_end = 101.0;

varying float v_local_z;

const float BAYER4X4[16] = float[16](
	 0.0 / 16.0,  8.0 / 16.0,  2.0 / 16.0, 10.0 / 16.0,
	12.0 / 16.0,  4.0 / 16.0, 14.0 / 16.0,  6.0 / 16.0,
	 3.0 / 16.0, 11.0 / 16.0,  1.0 / 16.0,  9.0 / 16.0,
	15.0 / 16.0,  7.0 / 16.0, 13.0 / 16.0,  5.0 / 16.0
);

void vertex() {
	v_local_z = VERTEX.z;
	vec4 clip_pos = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	if (jitter_strength > 0.001 && clip_pos.w > 0.0001) {
		vec2 grid = snap_resolution * 0.5;
		vec2 ndc = clip_pos.xy / clip_pos.w;
		vec2 snapped_ndc = floor(ndc * grid + 0.5) / grid;
		clip_pos.xy = mix(clip_pos.xy, snapped_ndc * clip_pos.w, jitter_strength);
	}
	POSITION = clip_pos;
}

void fragment() {
	float fade_t = 0.0;
	if (z_fade_end > z_fade_start && v_local_z > z_fade_start) {
		fade_t = clamp((v_local_z - z_fade_start) / (z_fade_end - z_fade_start), 0.0, 1.0);
		if (fade_t > 0.32) {
			float dissolve = smoothstep(0.32, 0.98, fade_t);
			int px = int(mod(floor(FRAGCOORD.x), 4.0));
			int py = int(mod(floor(FRAGCOORD.y), 4.0));
			float threshold = BAYER4X4[py * 4 + px];
			if (dissolve > threshold) {
				discard;
			}
		}
	}

	vec4 base = albedo_color;
	if (use_texture) {
		vec2 sampled_uv = mix(uv_rect.xy, uv_rect.zw, UV);
		base *= texture(albedo_texture, sampled_uv);
	}
	float dark_mult = 1.0 - smoothstep(0.0, 0.85, fade_t) * 0.94;
	base.rgb *= dark_mult;

	ALBEDO = mix(base.rgb, flash_color, flash_amount);
	ROUGHNESS = roughness_value;
	METALLIC = metallic_value;
	SPECULAR = 0.08 * dark_mult;
	vec3 em_base = use_texture ? (base.rgb * emission_color) : emission_color;
	EMISSION = em_base * emission_energy + flash_color * (flash_amount * 1.35 * dark_mult);
}
