shader_type sky;
// Sky for bad weather: a plain day gradient that rolls into a low, dark storm deck with moving cloud
// mottling, and lights up from inside when lightning strikes. The Weather node swaps it in only during a
// storm, so the clear-day sky stays whatever the scene uses. Works on Forward+ and Compatibility.
render_mode use_debanding;

uniform vec3 day_top : source_color = vec3(0.30, 0.48, 0.78);
uniform vec3 day_horizon : source_color = vec3(0.72, 0.80, 0.88);
uniform vec3 storm_top : source_color = vec3(0.11, 0.12, 0.15);
uniform vec3 storm_horizon : source_color = vec3(0.30, 0.33, 0.38);
uniform vec3 below : source_color = vec3(0.05, 0.09, 0.13); // under the horizon (mostly hidden by haze)
uniform float storm : hint_range(0.0, 1.0) = 0.0; // 0 = clear, 1 = full storm
uniform float flash : hint_range(0.0, 1.0) = 0.0; // lightning right now
uniform vec3 flash_dir = vec3(0.0, 0.3, 1.0); // where the strike is (world direction)
uniform float cloud_speed = 0.02; // how fast the storm deck drifts

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += a * noise(p);
		p = p * 2.03 + vec2(17.1, 9.2);
		a *= 0.5;
	}
	return v;
}

void sky() {
	vec3 d = EYEDIR;
	float up = clamp(d.y, 0.0, 1.0);
	float h = pow(1.0 - up, 3.0);
	vec3 col = mix(mix(day_top, day_horizon, h), mix(storm_top, storm_horizon, h), storm);

	// the storm deck: cloud mottling projected onto a flat layer overhead, thicker toward the horizon
	float deck = 0.0;
	if (d.y > -0.1) {
		vec2 uv = d.xz / (max(d.y, 0.0) + 0.12);
		deck = fbm(uv * 1.3 + TIME * cloud_speed * vec2(1.0, 0.35));
		float shade = mix(0.55, 1.25, smoothstep(0.25, 0.8, deck));
		col = mix(col, col * shade, storm * 0.85);
	}

	if (d.y < 0.0) {
		col = mix(col, below * mix(1.0, 0.45, storm), smoothstep(0.0, -0.12, d.y));
	}

	// lightning: the whole deck glows, most of all around the strike and in the thinner clouds
	float near = pow(max(dot(d, normalize(flash_dir)), 0.0), 6.0);
	col += vec3(0.72, 0.78, 1.0) * flash * (0.35 + 2.2 * near) * (0.6 + 0.8 * deck);

	COLOR = col;
}
