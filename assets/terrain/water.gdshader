shader_type spatial;
// Scrolling water: seamless noise panned in world space, so it tiles without seams and islands can move at the same speed.
// Teal to deep blue gradient, wave distortion, normal-map ripples, light foam and sun sparkles. Every sample is a seamless texture.

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap; // seamless NoiseTexture2D
uniform sampler2D normal_tex : hint_normal, repeat_enable, filter_linear_mipmap; // seamless NoiseTexture2D with as_normal_map
uniform vec4 deep_color : source_color = vec4(0.04, 0.24, 0.42, 1.0); // deep blue, also used toward the horizon
uniform vec4 shallow_color : source_color = vec4(0.07, 0.4, 0.48, 1.0); // teal
uniform vec2 scroll_velocity = vec2(0.0, 20.0); // world units per second on x and z (IslandSpawner in flight.tscn overrides this)
uniform float tile_size = 700.0; // world units covered by one noise tile
uniform float horizon_blend : hint_range(0.0, 1.0) = 0.4; // how much the far water fades to deep blue
uniform float wave_speed = 0.03; // extra ripple drift on top of the scroll, in tiles per second
uniform float wave_distortion : hint_range(0.0, 0.2) = 0.04; // how much the waves bend the color pattern
uniform float ripple_scale = 3.0; // ripple tiles per noise tile
uniform float ripple_strength : hint_range(0.0, 2.0) = 0.35; // normal map depth
uniform float foam_threshold : hint_range(0.0, 1.0) = 0.8; // higher means less foam
uniform float foam_amount : hint_range(0.0, 1.0) = 0.12;
uniform vec4 foam_color : source_color = vec4(0.9, 0.97, 1.0, 1.0);
uniform float sparkle_threshold : hint_range(0.0, 1.0) = 0.9; // higher means fewer sparkles
uniform float sparkle_intensity = 0.4;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.15;

varying vec2 world_xz;

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 uv = (world_xz - scroll_velocity * TIME) / tile_size; // moves with the flow, like the islands
	vec2 drift = vec2(wave_speed * TIME, wave_speed * 0.7 * TIME);

	// waves: a slow noise offsets where the color pattern is read
	vec2 wave = vec2(texture(noise_tex, uv * 0.5 + drift).r, texture(noise_tex, uv * 0.5 - drift + vec2(0.5)).r) - 0.5;
	vec2 wuv = uv + wave * wave_distortion;

	// two samples at different scales break up the repeat; both pan at the same world speed
	float n = (texture(noise_tex, wuv).r + texture(noise_tex, wuv * 1.7 + vec2(0.37, 0.61)).r) * 0.5;

	// ripples: two normal map layers drifting against each other
	vec3 n1 = texture(normal_tex, wuv * ripple_scale + drift).rgb;
	vec3 n2 = texture(normal_tex, wuv * ripple_scale * 1.3 - drift + vec2(0.21, 0.73)).rgb;
	NORMAL_MAP = normalize(n1 + n2 - 1.0) * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = ripple_strength;

	// gradient: teal in the bright patches, deep blue in the dark ones and toward the horizon
	float grazing = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 color = mix(deep_color.rgb, shallow_color.rgb, smoothstep(0.15, 0.85, n));
	color = mix(color, deep_color.rgb, grazing * grazing * horizon_blend);

	// foam on the wave crests
	float foam = smoothstep(foam_threshold, foam_threshold + 0.08, n) * foam_amount;
	ALBEDO = mix(color, foam_color.rgb, foam);

	// sparkles: small bright points that flicker as the two ripple layers cross
	float glint = texture(noise_tex, wuv * ripple_scale * 4.0 + drift * 3.0).r * texture(noise_tex, wuv * ripple_scale * 4.0 - drift * 3.0).r;
	EMISSION = foam_color.rgb * smoothstep(sparkle_threshold * sparkle_threshold, sparkle_threshold * sparkle_threshold + 0.03, glint) * sparkle_intensity;

	ROUGHNESS = roughness_value;
	SPECULAR = 0.6;
}
