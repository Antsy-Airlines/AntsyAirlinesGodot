shader_type canvas_item;

// Black screen with clouds drifting from top to bottom, faded in and out by SceneTransition.

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform float fade = 0.0; // 0 = clear, 1 = black with clouds
uniform float speed = 0.35; // screens per second the near clouds drift down (the far ones are slower)
uniform float coverage = 0.6; // higher = fewer clouds
uniform float softness = 0.3; // how soft the cloud edges are
uniform float brightness = 0.7; // how white the clouds get

void fragment() {
	vec2 uv = UV * vec2(SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, 1.0); // keeps clouds round on wide screens
	float far = texture(noise_tex, uv * 0.35 + vec2(0.0, -TIME * speed * 0.6)).r;
	float near = texture(noise_tex, uv * 0.6 + vec2(0.37, -TIME * speed)).r;
	float cloud = smoothstep(coverage, coverage + softness, far) * 0.5 + smoothstep(coverage, coverage + softness, near) * 0.5;
	COLOR = vec4(vec3(cloud * brightness), fade);
}
