shader_type spatial;
// Plane window glass: nearly clear head-on, more reflective and opaque at grazing angles (Fresnel), with a
// faint blue tint. In the rain, drops bead on the glass and run: down the windows while parked, streaming
// back along the side windows and up over the windscreen in flight. Each drop bends the view behind it.
// The Weather node sets rain/flow/back_dir per window (instance uniforms); with rain at 0 the glass is dry
// and the drop maths is skipped. Works on Forward+ and Compatibility.
render_mode blend_mix, cull_disabled, depth_draw_opaque, specular_schlick_ggx;

uniform vec4 tint : source_color = vec4(0.75, 0.87, 1.0, 1.0);
uniform float base_alpha : hint_range(0.0, 1.0) = 0.08; // looking straight through
uniform float edge_alpha : hint_range(0.0, 1.0) = 0.55; // at a grazing angle
uniform float fresnel_power : hint_range(0.5, 8.0) = 3.0;
uniform float drop_scale = 1.0; // bigger = bigger drops
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;

instance uniform float rain = 0.0; // 0 = dry, 1 = pouring
instance uniform float flow = 0.0; // 0 = parked (drops run down), 1 = flying (the airflow pushes them)
instance uniform vec3 back_dir = vec3(0.0, 0.0, -1.0); // world direction the air streams past the plane

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float hash1(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}

vec2 hash2(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}

// Beads sitting on the glass: one per cell, coming and going over time. Returns (mask, normal x, normal y).
vec3 beads(vec2 uv, float t, float amount) {
	vec2 cell = floor(uv);
	vec2 local = fract(uv) - 0.5;
	vec2 r = hash2(cell);
	vec2 offset = (r - 0.5) * 0.6;
	float size = mix(0.12, 0.3, r.x);
	vec2 d = local - offset;
	float life = fract(t * 0.15 + r.y);
	float shown = step(r.x * 0.9 + 0.1, amount) * smoothstep(1.0, 0.7, life);
	float m = smoothstep(size, size * 0.6, length(d)) * shown;
	return vec3(m, d / size * m);
}

// Drops running along -y, each leaving a broken trail of smaller beads. Returns (mask, normal x, normal y).
vec3 runners(vec2 uv, float t, float amount) {
	float col = floor(uv.x);
	float h = hash1(col);
	if (h > amount) {
		return vec3(0.0);
	}
	float x = fract(uv.x) - 0.5 - (h - 0.5) * 0.5;
	float lane = 4.0; // cells of height one drop runs through before the next one starts
	float y = uv.y / lane;
	float head = fract(y + t * (0.5 + h)); // where along the lane the drop is
	float wobble = sin(uv.y * 3.0 + h * 20.0) * 0.08;
	vec2 d = vec2((x + wobble) * 2.2, (head - 0.5) * lane * 1.6);
	float m = smoothstep(0.35, 0.2, length(d));
	// the trail behind the head (above it, since the drop runs down this lane)
	float trail_y = fract(uv.y * 2.0) - 0.5;
	float behind = smoothstep(0.5, 0.52, head) * (1.0 - head);
	float trail = smoothstep(0.12, 0.06, length(vec2((x + wobble) * 2.4, trail_y))) * behind * 1.6;
	float mask = max(m, trail);
	return vec3(mask, d * m * 0.5);
}

void fragment() {
	float fresnel = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), fresnel_power);
	vec3 glass = tint.rgb * mix(0.2, 0.9, fresnel);
	float glass_alpha = mix(base_alpha, edge_alpha, fresnel);
	ALBEDO = glass;
	ALPHA = glass_alpha;
	ROUGHNESS = 0.04;
	METALLIC = 0.0;
	SPECULAR = 0.9;

	if (rain > 0.001) {
		// a flat frame on the glass: "up" along the glass, "side" across it (in metres)
		vec3 n = normalize(world_normal);
		vec3 up = vec3(0.0, 1.0, 0.0) - n * dot(vec3(0.0, 1.0, 0.0), n);
		up = length(up) > 0.01 ? normalize(up) : vec3(0.0, 0.0, 1.0);
		vec3 side = normalize(cross(n, up));
		vec2 p = vec2(dot(world_pos, side), dot(world_pos, up));

		// which way the drops run on this pane: down when parked; in flight, back along the side windows and
		// up and over a pane that faces into the wind (the windscreen)
		vec3 air = normalize(back_dir);
		vec2 along = vec2(dot(air, side), dot(air, up));
		float into_wind = clamp(-dot(air, n), 0.0, 1.0);
		vec2 flight_dir = along + vec2(0.0, 1.2) * into_wind;
		vec2 dir = normalize(mix(vec2(0.0, -1.0), length(flight_dir) > 0.01 ? normalize(flight_dir) : vec2(0.0, 1.0), flow));
		// turning the frame so the drops run along -y
		vec2 ry = -dir;
		vec2 rx = vec2(ry.y, -ry.x);
		vec2 q = vec2(dot(p, rx), dot(p, ry)) / (0.06 * drop_scale);

		float speed = mix(0.25, 2.5, flow);
		vec3 b = beads(q * vec2(1.0, 1.0), TIME, rain);
		vec3 b2 = beads(q * 1.7 + 13.0, TIME * 1.3, rain * 0.8);
		vec3 r = runners(q * vec2(0.5, 0.25), TIME * speed, rain * mix(0.6, 1.0, flow));
		float m = clamp(b.x + b2.x * 0.7 + r.x, 0.0, 1.0);
		vec2 bend = (b.yz + b2.yz * 0.7 + r.yz);
		bend = bend.x * rx + bend.y * ry; // back into the glass frame (only used as a screen offset)

		// what's behind the glass, bent by the drops and a little blurred by the wet film
		vec3 behind = textureLod(screen_tex, SCREEN_UV + bend * 0.035, 1.0 + rain * 1.5 + m).rgb;
		float wet = clamp(m * 0.92 + rain * 0.18, 0.0, 0.95);
		float alpha = glass_alpha + wet * (1.0 - glass_alpha);
		ALPHA = alpha;
		ALBEDO = glass * glass_alpha / max(alpha, 0.001);
		EMISSION = behind * 0.9 * wet / max(alpha, 0.001);
		ROUGHNESS = mix(0.04, 0.02, m);
	}
}
