shader_type canvas_item;
// Red edge vignette that closes in as the plane gets closer to crashing.

uniform float strength : hint_range(0.0, 1.0) = 0.0; // 0 = invisible, 1 = about to crash
uniform float pulse : hint_range(0.0, 1.0) = 0.0; // heartbeat, 0..1
uniform vec4 tint : source_color = vec4(0.55, 0.0, 0.0, 1.0);

void fragment() {
	vec2 uv = UV - 0.5;
	uv.x *= 1.4; // wider screens: keep the vignette oval
	float d = length(uv);
	float inner = mix(0.62, 0.38, strength);
	float edge = smoothstep(inner, 0.85, d);
	float a = edge * strength * (0.55 + 0.3 * pulse);
	COLOR = vec4(tint.rgb, clamp(a, 0.0, 0.85));
}
