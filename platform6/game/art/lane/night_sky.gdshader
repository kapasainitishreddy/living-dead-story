shader_type sky;
// Original painted dusk: gradient, banked cloud, a few stars and the shore's moon.
uniform vec3 top : source_color = vec3(0.075, 0.10, 0.21);
uniform vec3 horizon : source_color = vec3(0.40, 0.36, 0.50);
uniform vec3 moon_direction = vec3(0.1, 0.4, -0.9);
uniform float cloud = 0.5;
float hash(vec2 p) { p = fract(p * vec2(123.34, 345.45)); p += dot(p, p + 34.345); return fract(p.x * p.y); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
void sky() {
	float h = clamp(EYEDIR.y, 0.0, 1.0);
	vec3 c = mix(horizon, top, pow(h, 0.48));
	vec2 q = EYEDIR.xz / (h + 0.22);
	float bank = noise(q * vec2(1.1, 2.6)) * 0.6 + noise(q * vec2(2.6, 6.0)) * 0.4;
	float m = dot(EYEDIR, normalize(moon_direction));
	vec2 grid = EYEDIR.xz / (h + 0.4) * 34.0;
	float star = step(0.985, hash(floor(grid))) * smoothstep(0.32, 0.05, length(fract(grid) - 0.5));
	c += star * smoothstep(0.12, 0.5, h) * (1.0 - cloud * 0.8) * 0.8;
	c = mix(c, horizon * 1.12 + 0.02, smoothstep(0.52, 0.78, bank) * cloud * smoothstep(0.0, 0.1, h));
	c += vec3(0.55, 0.60, 0.75) * pow(max(m, 0.0), 60.0) * 0.45;
	c = mix(c, vec3(0.96, 0.94, 0.86), smoothstep(0.99885, 0.9991, m));
	COLOR = c;
}
