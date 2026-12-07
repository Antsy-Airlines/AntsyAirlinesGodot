shader_type sky;
// Sky for bad weather and night: a plain day gradient that rolls into a low, dark storm deck with moving cloud
// mottling, and lights up from inside when lightning strikes. At night it goes deep blue with twinkling stars
// and a moon where the scene's main light (the moonlight) comes from; the storm deck hides them.
// The Weather node swaps it in only during a storm or at night, so the clear-day sky stays whatever the
// scene uses. Works on Forward+ and Compatibility.
render_mode use_debanding;

uniform vec3 day_top : source_color = vec3(0.30, 0.48, 0.78);
uniform vec3 day_horizon : source_color = vec3(0.72, 0.80, 0.88);
uniform vec3 storm_top : source_color = vec3(0.11, 0.12, 0.15);
uniform vec3 storm_horizon : source_color = vec3(0.30, 0.33, 0.38);
uniform vec3 below : source_color = vec3(0.05, 0.09, 0.13); // under the horizon (mostly hidden by haze)
uniform vec3 night_top : source_color = vec3(0.006, 0.012, 0.035);
uniform vec3 night_horizon : source_color = vec3(0.035, 0.055, 0.1);
uniform vec3 moon_color : source_color = vec3(0.92, 0.95, 1.0);
uniform float storm : hint_range(0.0, 1.0) = 0.0; // 0 = clear, 1 = full storm
uniform float night : hint_range(0.0, 1.0) = 0.0; // 0 = day, 1 = night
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
	vec3 night_col = mix(night_top, night_horizon, h) * mix(1.0, 0.55, storm);
	col = mix(col, night_col, night);

	// the storm deck: cloud mottling projected onto a flat layer overhead, thicker toward the horizon
	float deck = 0.0;
	if (d.y > -0.1) {
		vec2 uv = d.xz / (max(d.y, 0.0) + 0.12);
		deck = fbm(uv * 1.3 + TIME * cloud_speed * vec2(1.0, 0.35));
		float shade = mix(0.55, 1.25, smoothstep(0.25, 0.8, deck));
		col = mix(col, col * shade, storm * 0.85);
	}

	// stars and the moon, hidden by the storm deck
	float clear = (1.0 - storm) * night * smoothstep(-0.02, 0.12, d.y);
	if (clear > 0.0) {
		vec3 cell = floor(d * 220.0);
		float r = fract(sin(dot(cell, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
		vec3 centre = (cell + 0.5) / 220.0;
		float star = step(0.9965, r) * smoothstep(0.0045, 0.0, length(d - normalize(centre)));
		float twinkle = 0.6 + 0.4 * sin(TIME * (2.0 + r * 9.0) + r * 60.0);
		col += vec3(0.85, 0.9, 1.0) * star * twinkle * clear * mix(0.6, 2.2, fract(r * 91.7));
		if (LIGHT0_ENABLED) {
			float m = dot(d, LIGHT0_DIRECTION);
			col += moon_color * smoothstep(0.99935, 0.9995, m) * 2.5 * clear; // the disc
			col += vec3(0.25, 0.3, 0.45) * pow(max(m, 0.0), 60.0) * 0.5 * clear; // the glow around it
		}
	}

	if (d.y < 0.0) {
		col = mix(col, below * mix(1.0, 0.45, storm) * mix(1.0, 0.15, night), smoothstep(0.0, -0.12, d.y));
	}

	// lightning: the whole deck glows, most of all around the strike and in the thinner clouds
	float near = pow(max(dot(d, normalize(flash_dir)), 0.0), 6.0);
	col += vec3(0.72, 0.78, 1.0) * flash * (0.35 + 2.2 * near) * (0.6 + 0.8 * deck);

	COLOR = col;
}
