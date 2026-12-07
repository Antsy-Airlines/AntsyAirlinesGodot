shader_type canvas_item;

// Clouds that sweep in from the edges of the screen to fill it, a black screen with clouds drifting down it while
// covered, and the clouds parting from the middle to reveal the scene again. SceneTransition drives fade.

#include "res://assets/ui/shaders/dither.gdshaderinc"

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform float fade = 0.0; // 0 = clear, 1 = covered (black with clouds)
uniform float speed = 0.08; // screens per second the nearest clouds drift down (the far ones are slower)
uniform float coverage = 0.52; // higher = fewer clouds while covered
uniform float softness = 0.4; // how soft the cloud edges are
uniform float brightness = 0.7; // how white the clouds get while covered
uniform bool show_clouds = true; // off when SceneTransition has real cloud pictures to show instead
uniform float dither_levels = 2.0; // hard steps the clouds and the black are drawn in (PSX dithering)

float layer(vec2 uv, float scale, float drift, vec2 offset) {
	// one parallax layer: a slice of the noise drifting down, swaying a little sideways
	vec2 p = uv * scale + offset + vec2(sin(TIME * 0.21 + offset.x * 6.0) * 0.02, -TIME * speed * drift);
	return texture(noise_tex, p).r;
}

void fragment() {
	float aspect = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	vec2 uv = UV * vec2(aspect, 1.0); // keeps clouds round on wide screens

	// three layers far to near: bigger, faster and brighter the nearer they are
	float far = layer(uv, 0.22, 0.45, vec2(0.11, 0.0));
	float mid = layer(uv, 0.34, 0.7, vec2(0.53, 0.29));
	float near = layer(uv, 0.5, 1.0, vec2(0.87, 0.61));

	// the cloud front: starts beyond the screen's edges and closes in on the middle as fade goes to 1,
	// ragged with the noise so it never shows a hard ring; parting runs the same path backwards
	vec2 centred = (UV - 0.5) * vec2(aspect, 1.0);
	float edge = length(centred) / length(vec2(aspect, 1.0) * 0.5); // 0 middle, 1 corners
	float front = mix(1.3, -0.8, fade);
	float ragged = edge + (mid - 0.5) * 0.5;
	float covered = smoothstep(front - 0.05, front + 0.3, ragged);
	float at_front = 1.0 - smoothstep(0.0, 0.35, abs(ragged - front - 0.12)); // the rolling edge is thick and bright

	// clouds get thicker and whiter at the rolling front, and settle into scattered clouds once covered
	float thick = coverage - 0.25 * at_front * (1.0 - fade * fade);
	float cloud = smoothstep(thick, thick + softness, far) * 0.35
		+ smoothstep(thick, thick + softness, mid) * 0.35
		+ smoothstep(thick - 0.05, thick + softness, near) * 0.5;
	cloud = clamp(cloud, 0.0, 1.0) * covered;
	float shade = mix(brightness, 0.95, at_front * (1.0 - fade));
	float cloud_alpha = show_clouds ? cloud : 0.0;

	// black closes in a little behind the clouds, so the scene darkens under them rather than cutting out
	float black = covered * smoothstep(0.15, 0.85, fade);
	float alpha = cloud_alpha + black * (1.0 - cloud_alpha);
	vec3 colour = alpha > 0.0 ? vec3(shade) * cloud_alpha / alpha : vec3(0.0);
	COLOR = vec4(colour, dither_alpha(alpha, FRAGCOORD.xy, dither_levels));
}
