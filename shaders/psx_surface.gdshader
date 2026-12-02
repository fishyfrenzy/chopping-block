shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled;

uniform vec4 albedo_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform sampler2D albedo_texture : source_color, filter_nearest, repeat_enable;
uniform bool use_texture = false;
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

void vertex() {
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
	vec4 base = albedo_color;
	if (use_texture) {
		base *= texture(albedo_texture, UV);
	}
	ALBEDO = mix(base.rgb, flash_color, flash_amount);
	ROUGHNESS = roughness_value;
	METALLIC = metallic_value;
	SPECULAR = 0.08;
	vec3 em_base = use_texture ? (base.rgb * emission_color) : emission_color;
	EMISSION = em_base * emission_energy + flash_color * (flash_amount * 1.35);
}
