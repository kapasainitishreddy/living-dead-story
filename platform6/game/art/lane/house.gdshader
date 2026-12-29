shader_type spatial;
render_mode diffuse_toon, specular_disabled;
// Night pass over the CC0 Kenney suburban colormap: glass in the palette is
// found by its palette swatch and lit from inside, a room at a time.
uniform sampler2D colormap : source_color, filter_nearest;
uniform vec3 wall : source_color = vec3(0.80, 0.76, 0.72);
uniform vec3 roof : source_color = vec3(0.42, 0.40, 0.52);
uniform float seed = 1.0;
varying vec3 local;
varying flat vec3 side;
float hash(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
void vertex() { local = VERTEX; side = round(NORMAL); }
void fragment() {
	vec3 c = texture(colormap, UV).rgb;
	float glass = step(0.70, UV.x) * step(UV.x, 0.77) * step(UV.y, 0.5); // the palette's glass swatch
	float green = step(c.r * 1.35, c.g) * step(c.b * 1.1, c.g);
	float white = step(0.62, min(c.r, min(c.g, c.b)));
	vec3 tint = mix(c, c * wall, white);
	tint = mix(tint, roof, green * step(0.45, local.y));
	tint = mix(tint, vec3(0.24, 0.34, 0.30), green * step(local.y, 0.45));
	// One household per storey and side: no pane can flicker between two rooms.
	float room = hash(vec3(side.x, step(0.58, local.y), side.z) + seed);
	float lit = step(0.38, room);
	ALBEDO = mix(tint, vec3(0.10, 0.13, 0.20), glass);
	EMISSION = glass * lit * mix(vec3(1.0, 0.70, 0.36), vec3(1.0, 0.84, 0.62), fract(room * 7.0)) * 0.95;
	ROUGHNESS = 1.0;
}
