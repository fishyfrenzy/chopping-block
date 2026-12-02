shader_type canvas_item;

// PSX 15-bit color crush + 4x4 ordered Bayer dithering + overhead lamp vignette
uniform float color_levels : hint_range(4.0, 64.0) = 24.0;
uniform float dither_strength : hint_range(0.0, 1.5) = 0.95;
uniform float vignette_intensity : hint_range(0.0, 2.0) = 0.78;
uniform float vignette_softness : hint_range(0.1, 1.5) = 0.62;
uniform float scanline_strength : hint_range(0.0, 0.3) = 0.06;

// Transient impact flash driven by main.gd
uniform vec3 screen_flash_color : source_color = vec3(0.95, 0.15, 0.12);
uniform float screen_flash_amount : hint_range(0.0, 1.0) = 0.0;

const float BAYER_4X4[16] = {
	 0.0 / 16.0,  8.0 / 16.0,  2.0 / 16.0, 10.0 / 16.0,
	12.0 / 16.0,  4.0 / 16.0, 14.0 / 16.0,  6.0 / 16.0,
	 3.0 / 16.0, 11.0 / 16.0,  1.0 / 16.0,  9.0 / 16.0,
	15.0 / 16.0,  7.0 / 16.0, 13.0 / 16.0,  5.0 / 16.0
};

float bayer4x4(ivec2 p) {
	int x = clamp(p.x, 0, 3);
	int y = clamp(p.y, 0, 3);
	return BAYER_4X4[y * 4 + x] - 0.5;
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	vec3 col = tex.rgb;

	// Harsh tabletop spotlight vignette
	vec2 centered = UV - vec2(0.5, 0.48);
	float dist = length(centered * vec2(1.15, 1.0));
	float vig = smoothstep(0.32, 0.32 + vignette_softness, dist);
	col *= 1.0 - vig * vignette_intensity;

	// Subtle horizontal CRT scanlines locked to PSX framebuffer pixels
	vec2 px = floor(UV / TEXTURE_PIXEL_SIZE);
	float scan = 1.0 - scanline_strength * step(0.5, fract(px.y * 0.5));
	col *= scan;

	// Transient screen flash (win / lose impact)
	col = mix(col, screen_flash_color, screen_flash_amount * 0.38);

	// 4x4 Bayer ordered dithering + 15-bit PS1 color crush
	float threshold = bayer4x4(ivec2(mod(px, 4.0))) * (dither_strength / color_levels);
	col = clamp(col + threshold, 0.0, 1.0);
	col = floor(col * color_levels + 0.5) / color_levels;

	COLOR = vec4(col, tex.a);
}
