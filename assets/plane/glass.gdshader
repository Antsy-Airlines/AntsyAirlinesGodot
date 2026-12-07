shader_type spatial;
// Plane window glass: nearly clear head-on, more reflective and opaque at grazing angles (Fresnel), with a
// faint blue tint. Works on Forward+ and Compatibility.
render_mode blend_mix, cull_disabled, depth_draw_opaque, specular_schlick_ggx;

uniform vec4 tint : source_color = vec4(0.75, 0.87, 1.0, 1.0);
uniform float base_alpha : hint_range(0.0, 1.0) = 0.08; // looking straight through
uniform float edge_alpha : hint_range(0.0, 1.0) = 0.55; // at a grazing angle
uniform float fresnel_power : hint_range(0.5, 8.0) = 3.0;

void fragment() {
	float fresnel = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), fresnel_power);
	ALBEDO = tint.rgb * mix(0.2, 0.9, fresnel);
	ALPHA = mix(base_alpha, edge_alpha, fresnel);
	ROUGHNESS = 0.04;
	METALLIC = 0.0;
	SPECULAR = 0.9;
}
