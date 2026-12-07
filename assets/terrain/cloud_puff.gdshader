shader_type spatial;
// One puff of a cloud: a camera-facing quad with a soft, noisy round shape, bright on top and grey
// underneath like a real cumulus. Many puffs together make a cloud (see scripts/flight/cloud_field.gd).
// Depth fog still applies, so far clouds melt into the haze. Works on Forward+ and Compatibility.
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec4 lit_color : source_color = vec4(1.0, 0.98, 0.95, 1.0); // sunlit top
uniform vec4 shade_color : source_color = vec4(0.66, 0.70, 0.78, 1.0); // shadowed underside
uniform float opacity : hint_range(0.0, 1.0) = 0.9;
uniform float near_fade = 30.0; // metres: puffs closer than this fade out, so the camera never pops into one

varying float seed;
varying float view_depth;

void vertex() {
	// face the camera (keeps the instance's scale)
	vec3 scale = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(normalize(INV_VIEW_MATRIX[0].xyz) * scale.x, 0.0),
		vec4(normalize(INV_VIEW_MATRIX[1].xyz) * scale.y, 0.0),
		vec4(normalize(INV_VIEW_MATRIX[2].xyz) * scale.z, 0.0),
		MODEL_MATRIX[3]);
	seed = fract(MODEL_MATRIX[3].x * 0.0137 + MODEL_MATRIX[3].z * 0.0071);
	view_depth = -(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z;
}

void fragment() {
	vec2 p = UV - 0.5;
	float n = texture(noise_tex, UV * 0.7 + seed * 7.0).r;
	float n2 = texture(noise_tex, UV * 1.9 + seed * 3.0).r;
	float d = length(p) * 2.0 + (n - 0.5) * 0.55 + (n2 - 0.5) * 0.2;
	float shape = 1.0 - smoothstep(0.55, 1.0, d);
	float up = clamp(1.0 - UV.y + (n - 0.5) * 0.3, 0.0, 1.0); // 1 at the top of the puff
	ALBEDO = mix(shade_color.rgb, lit_color.rgb, smoothstep(0.15, 0.85, up));
	ALPHA = shape * opacity * smoothstep(near_fade * 0.5, near_fade, view_depth);
}
