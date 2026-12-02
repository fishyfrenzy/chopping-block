shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

uniform vec4 beam_color : source_color = vec4(1.0, 0.84, 0.56, 0.16);
uniform float edge_softness : hint_range(0.5, 5.0) = 1.85;
uniform float top_fade : hint_range(0.01, 0.5) = 0.08;
uniform float bottom_fade : hint_range(0.1, 1.0) = 0.92;
uniform float dust_strength : hint_range(0.0, 0.6) = 0.22;
uniform float dust_speed : hint_range(0.0, 2.0) = 0.14;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	// Soft Fresnel fade so cone edges dissolve smoothly like real volumetric haze
	float ndotv = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float fresnel = pow(clamp(ndotv, 0.0, 1.0), edge_softness);

	// Vertical attenuation from lamp shade mouth (UV.y = 0) down to desk (UV.y = 1)
	float v_top = smoothstep(0.0, top_fade, UV.y);
	float v_bot = 1.0 - smoothstep(0.12, bottom_fade, UV.y);
	float vertical = v_top * pow(max(v_bot, 0.0), 1.25);

	// Subtle slowly drifting dusty air haze
	float n1 = value_noise(vec2(UV.x * 8.0 + TIME * dust_speed * 0.4, UV.y * 5.0 - TIME * dust_speed));
	float n2 = value_noise(vec2(UV.x * 16.0 - TIME * dust_speed * 0.25, UV.y * 10.0 + TIME * dust_speed * 0.6));
	float dust = mix(1.0 - dust_strength, 1.0 + dust_strength, n1 * 0.65 + n2 * 0.35);

	float intensity = beam_color.a * fresnel * vertical * dust;
	ALBEDO = beam_color.rgb * intensity;
	ALPHA = clamp(intensity, 0.0, 0.65);
}
