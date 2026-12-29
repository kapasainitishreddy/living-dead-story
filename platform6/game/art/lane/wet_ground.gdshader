shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// Original wet paving. One draw: setts, puddles and lamp reflections. The lamp
// streaks are analytic (a mirrored ray against each lamp), so no reflection probe
// or screen texture is needed on mobile or web.
uniform vec3 stone : source_color = vec3(0.36, 0.37, 0.44);
uniform vec3 sky : source_color = vec3(0.16, 0.20, 0.34);
uniform float wetness = 0.8;
uniform float water = 0.0; // 1.0 = open canal
uniform float motion = 1.0;
uniform vec4 lamps[8]; // xyz position, w strength
uniform vec3 lamp_color : source_color = vec3(1.0, 0.72, 0.38);
uniform vec3 moon_direction = vec3(0.1, 0.4, -0.9);
varying vec3 world;
float hash(vec2 p) { p = fract(p * vec2(123.34, 345.45)); p += dot(p, p + 34.345); return fract(p.x * p.y); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
void vertex() { world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = world.xz;
	float row = floor(p.y / 0.42);
	vec2 cell = vec2(p.x / 0.66 + mod(row, 2.0) * 0.5, p.y / 0.42);
	vec2 inside = abs(fract(cell) - 0.5);
	float fade = clamp(1.0 - distance(world, CAMERA_POSITION_WORLD) / 26.0, 0.0, 1.0);
	float seam = max(smoothstep(0.455, 0.5, inside.x), smoothstep(0.43, 0.5, inside.y)) * fade;
	float tone = hash(floor(cell));
	float pool = smoothstep(0.50, 0.66, noise(p * 0.42) * 0.7 + noise(p * 1.1 + 7.0) * 0.36);
	float t = TIME * motion;
	float gloss = mix(wetness * mix(0.30, 1.0, pool), 1.0, water);
	vec3 base = stone * (0.84 + 0.24 * tone) * (1.0 - 0.34 * seam);
	base = mix(base, stone * 0.42, pool * wetness * 0.75);
	base = mix(base, vec3(0.05, 0.09, 0.16), water);
	vec2 ripple = vec2(noise(p * 3.1 + t * 0.5), noise(p * 3.1 + 19.0 - t * 0.4)) - 0.5;
	float rough = mix(0.10 * (1.0 - pool) + 0.015, 0.075, water);
	vec3 n = normalize(vec3(ripple.x * rough, 1.0, ripple.y * rough));
	vec3 view = normalize(world - CAMERA_POSITION_WORLD);
	vec3 mirror = reflect(view, n);
	float fresnel = 0.16 + 0.84 * pow(1.0 - clamp(-view.y, 0.0, 1.0), 3.0);
	vec3 light = sky * fresnel * 1.1;
	for (int i = 0; i < 8; i++) {
		if (lamps[i].w <= 0.0) continue;
		vec3 to_lamp = lamps[i].xyz - world;
		vec3 miss = to_lamp - mirror * max(dot(to_lamp, mirror), 0.0);
		// Streaks run toward the viewer: forgive vertical error far more than sideways.
		float d = dot(miss.xz, miss.xz) * 3.2 + miss.y * miss.y * 0.16;
		light += lamp_color * lamps[i].w * exp(-d * 3.0) * (0.35 + fresnel);
	}
	float moon = max(dot(mirror, normalize(moon_direction)), 0.0);
	light += vec3(0.72, 0.80, 0.95) * pow(moon, mix(260.0, 90.0, water)) * 0.8;
	ALBEDO = base;
	EMISSION = light * gloss * 0.62;
}
void light() { DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * LIGHT_COLOR * ALBEDO * 0.62; }
