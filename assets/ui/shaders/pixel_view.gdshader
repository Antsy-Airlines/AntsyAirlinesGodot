shader_type canvas_item;

// The PSX look for the whole 3D view (PixelView): the finished 3D picture is shown as big hard-edged pixels, one
// colour per block x block screen pixels (like the item picker's little worlds, drawn small and scaled up without
// smoothing). Optionally the colours are cut down to a few levels per channel with ordered (Bayer) dithering.
// It sits on a CanvasLayer under every HUD, so it reads only the 3D and the UI above it stays sharp.

#include "res://assets/ui/shaders/dither.gdshaderinc"

uniform sampler2D screen : hint_screen_texture, filter_nearest;
uniform float block = 3.0; // screen px per big pixel (1: sharp, nothing changes)
uniform float color_levels = 0.0; // levels per colour channel, dithered between (0: off, full colour)

void fragment() {
	// the block this pixel is in, and the colour at that block's centre
	vec2 cell = floor(FRAGCOORD.xy / block);
	vec2 centre = (cell + 0.5) * block * SCREEN_PIXEL_SIZE;
	vec3 color = texture(screen, centre).rgb;

	// fewer colours: each channel rounds up or down by the dither pattern (one dot per block)
	if (color_levels >= 2.0) {
		float steps = color_levels - 1.0;
		float threshold = bayer4(cell * DITHER_CELL);
		color = floor(color * steps + threshold) / steps;
	}
	COLOR = vec4(color, 1.0);
}
