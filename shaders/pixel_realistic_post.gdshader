shader_type canvas_item;

// Pos-processamento 3D-para-Pixel realista (alta fantasia sombria).
// Sem deteccao de borda, sem cel-shading e sem contornos escuros.

uniform vec2 pixel_resolution = vec2(640.0, 360.0);
uniform float saturation : hint_range(0.0, 1.5) = 0.72;
uniform float contrast : hint_range(0.5, 1.5) = 1.06;
uniform float brightness : hint_range(-0.2, 0.2) = -0.015;
uniform vec3 shadow_tint : source_color = vec3(0.76, 0.82, 0.88);
uniform vec3 highlight_tint : source_color = vec3(1.04, 0.96, 0.86);
uniform float dither_strength : hint_range(0.0, 0.15) = 0.032;
uniform float color_levels : hint_range(8.0, 64.0) = 28.0;
uniform float vignette_strength : hint_range(0.0, 0.6) = 0.24;
uniform float warm_preserve : hint_range(0.0, 1.0) = 0.75;

float bayer4x4(ivec2 pos) {
	int x = pos.x & 3;
	int y = pos.y & 3;
	vec4 row0 = vec4(0.0, 8.0, 2.0, 10.0) / 16.0;
	vec4 row1 = vec4(12.0, 4.0, 14.0, 6.0) / 16.0;
	vec4 row2 = vec4(3.0, 11.0, 1.0, 9.0) / 16.0;
	vec4 row3 = vec4(15.0, 7.0, 13.0, 5.0) / 16.0;
	vec4 row = (y == 0) ? row0 : ((y == 1) ? row1 : ((y == 2) ? row2 : row3));
	float val = (x == 0) ? row.x : ((x == 1) ? row.y : ((x == 2) ? row.z : row.w));
	return val - 0.5;
}

void fragment() {
	vec4 src = texture(TEXTURE, UV);
	vec3 col = src.rgb;

	float luma = dot(col, vec3(0.2126, 0.7152, 0.0722));

	// Preserva saturacao quente (lampiao, fogueira, forja, braseiro).
	float warm_mask = clamp((col.r - col.b) * 2.4, 0.0, 1.0) * smoothstep(0.18, 0.72, luma);
	float eff_sat = mix(saturation, max(saturation, 1.02), warm_mask * warm_preserve);
	col = mix(vec3(luma), col, eff_sat);

	// Split grading frio nas sombras (ardosia/chuva) e quente nas altas luzes.
	vec3 tint = mix(shadow_tint, highlight_tint, smoothstep(0.22, 0.78, luma));
	col *= tint;

	// Contraste e brilho discretos.
	col = (col - 0.5) * contrast + 0.5 + brightness;

	// Dithering Bayer 4x4 alinhado 1:1 com a grade interna do SubViewport.
	ivec2 px = ivec2(floor(UV * pixel_resolution));
	float dither = bayer4x4(px) * dither_strength;
	col = clamp(col + dither, 0.0, 1.0);

	// Quantizacao suave para leitura pixel artesanal sem perda de material.
	col = floor(col * color_levels + 0.5) / color_levels;

	// Vinheta atmosferica discreta.
	vec2 centered = UV - vec2(0.5);
	float dist = dot(centered, centered) * 2.2;
	float vig = 1.0 - clamp(dist * vignette_strength, 0.0, 0.6);
	col *= vig;

	COLOR = vec4(clamp(col, 0.0, 1.0), src.a);
}
