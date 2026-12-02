shader_type canvas_item;

uniform vec4 crimson_dark : source_color = vec4(0.24, 0.025, 0.025, 1.0);
uniform vec4 crimson_mid : source_color = vec4(0.46, 0.045, 0.04, 1.0);
uniform float grain_strength : hint_range(0.0, 0.25) = 0.075;
uniform float line_strength : hint_range(0.0, 0.35) = 0.14;

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

void fragment() {
	vec2 uv = UV;

	// Left-to-right grungy blood-red fade that opens completely over the right-side 3D hand
	float left_mask = 1.0 - smoothstep(0.28, 0.64, uv.x + (uv.y - 0.5) * 0.14);

	// Concentric butcher-ledger / ritual compass rings centered slightly left-top (echoing map linework)
	vec2 aspect_uv = vec2(uv.x * 1.777, uv.y);
	vec2 ring_center = vec2(0.55, 0.36);
	vec2 dvec = aspect_uv - ring_center;
	float dist = length(dvec);
	float angle = atan(dvec.y, dvec.x);

	float rings = smoothstep(0.965, 0.995, abs(sin(dist * 26.0)));
	float spokes = smoothstep(0.982, 0.998, abs(sin(angle * 10.0)));
	float scratches = smoothstep(0.975, 0.999, sin(uv.y * 190.0 + sin(uv.x * 28.0) * 1.4));
	float linework = max(max(rings * 0.65, spokes * 0.45), scratches * 0.35);

	// Organic blotchy blood-stain modulation
	float blotch = 0.5 + 0.5 * sin(uv.x * 9.0 + sin(uv.y * 7.5)) * cos(uv.y * 8.0 - uv.x * 5.0);
	vec3 col = mix(crimson_dark.rgb, crimson_mid.rgb, blotch * 0.72);

	// Subtle worn parchment-red linework
	col += vec3(0.42, 0.12, 0.10) * linework * line_strength * (0.45 + 0.55 * left_mask);

	// Animated coarse PSX film grain
	float t_step = floor(TIME * 12.0);
	float grain = (hash21(floor(uv * vec2(426.0, 240.0)) + t_step) - 0.5) * grain_strength;
	col += vec3(grain);

	// Subtle edge vignette across the entire screen so the 3D hand sits in dramatic moody shadows
	vec2 centered = (uv - 0.5) * 2.0;
	float edge_vig = smoothstep(0.72, 1.42, length(centered * vec2(0.88, 1.05)));

	float alpha = clamp(left_mask * 0.84 + edge_vig * 0.46, 0.0, 0.94);
	vec3 final_rgb = mix(vec3(0.02, 0.01, 0.01), col, clamp(left_mask * 1.15, 0.0, 1.0));
	COLOR = vec4(final_rgb, alpha);
}
