shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, diffuse_lambert, specular_schlick_ggx;

uniform vec4 glass_color : source_color = vec4(0.62, 0.66, 0.50, 0.28);
uniform vec3 rim_color : source_color = vec3(0.84, 0.80, 0.64);
uniform float rim_power : hint_range(0.5, 6.0) = 2.2;
uniform float rim_strength : hint_range(0.0, 2.0) = 0.58;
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
	float grime = 0.18;
	if (use_texture) {
		vec4 tex = texture(albedo_texture, UV);
		base.rgb *= tex.rgb;
		// Darker/cloudier smudges on the Mason jar texture become visibly dirtier & more opaque!
		float lum = dot(tex.rgb, vec3(0.32, 0.48, 0.20));
		grime = clamp((0.88 - lum) * 1.15, 0.06, 0.85);
	}
	ALBEDO = mix(base.rgb, rim_color, fresnel * rim_strength * (1.0 - grime * 0.45));
	ALPHA = clamp(base.a + grime * 0.42 + fresnel * 0.44, 0.20, 0.88);
	ROUGHNESS = mix(0.22, 0.88, grime);
	METALLIC = 0.04;
	EMISSION = rim_color * fresnel * 0.10 * (1.0 - grime * 0.5);
}
