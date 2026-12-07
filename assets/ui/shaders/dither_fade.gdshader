shader_type canvas_item;

// A ColorRect fade in the PSX style: its colour's alpha is drawn as a dithered dot pattern in a few hard steps.
// Tween the ColorRect's color (or modulate) alpha as usual.

#include "res://assets/ui/shaders/dither.gdshaderinc"

uniform float levels = 1.0; // hard steps between clear and covered (1: every pixel is fully on or off)

void fragment() {
	COLOR.a = dither_alpha(COLOR.a, FRAGCOORD.xy, levels);
}
