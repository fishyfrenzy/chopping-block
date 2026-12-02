shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, diffuse_lambert, specular_schlick_ggx;

uniform vec4 glass_color : source_color = vec4(0.76, 0.88, 0.84, 0.22);
uniform vec3 rim_color : source_color = vec3(0.95, 0.92, 0.82);
uniform float rim_power : hint_range(0.5, 6.0) = 2.4;
uniform float rim_strength : hint_range(0.0, 2.0) = 0.65;
uniform sampler2D albedo_texture : source_color, filter_nearest, repeat_enable;
uniform bool use_texture = false;

uniform float jitter_strength : hint_range(0.0, 1.0) = 0.45;
uniform vec2 snap_resolution = vec2(320.0, 240.0);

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
	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), rim_power);
	vec4 base = glass_color;
	if (use_texture) {
		vec4 tex = texture(albedo_texture, UV);
		base.rgb *= tex.rgb;
	}
	ALBEDO = mix(base.rgb, rim_color, fresnel * rim_strength);
	ALPHA = clamp(base.a + fresnel * 0.48, 0.12, 0.82);
	ROUGHNESS = 0.16;
	METALLIC = 0.08;
	EMISSION = rim_color * fresnel * 0.14;
}
