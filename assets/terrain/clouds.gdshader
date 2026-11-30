shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap; 
uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 0.45); 
uniform vec2 scroll_velocity = vec2(0.0, 8.0);
uniform float tile_size = 600.0; 
uniform float coverage = 0.68; 
uniform float softness = 0.15; 

varying vec2 world_xz;

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	float n = texture(noise_tex, (world_xz - scroll_velocity * TIME) / tile_size).r;
	float edge = 1.0 - smoothstep(0.35, 0.5, max(abs(UV.x - 0.5), abs(UV.y - 0.5))); // hides the plane's border
	ALBEDO = tint.rgb;
	ALPHA = smoothstep(coverage, coverage + softness, n) * tint.a * edge;
}
