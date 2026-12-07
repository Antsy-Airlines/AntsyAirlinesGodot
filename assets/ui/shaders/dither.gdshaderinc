// Ordered (4x4 Bayer) dithering for the PSX look: a smooth fade becomes a few hard steps, with a fixed dot
// pattern between them instead of see-through blending. Shared by the fades (dither_fade.gdshader) and the
// scene transition's clouds.

const float DITHER_CELL = 2.0; // screen px per dither dot
const float BAYER[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);

float bayer4(vec2 frag) {
	// the pattern's threshold (0 to 1) for this screen pixel
	ivec2 cell = ivec2(mod(floor(frag / DITHER_CELL), 4.0));
	return (BAYER[cell.x + cell.y * 4] + 0.5) / 16.0;
}

float dither_alpha(float alpha, vec2 frag, float levels) {
	// alpha snapped to one of `levels` steps, each pixel rounding up or down by the pattern
	float scaled = clamp(alpha, 0.0, 1.0) * levels;
	float base = floor(scaled);
	return min((base + step(bayer4(frag), scaled - base)) / levels, 1.0);
}
