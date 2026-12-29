shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled;
// Water film in the shape of a sole and heel: a pale sheen with a soft rim.
varying float wet;
void vertex() { wet = INSTANCE_CUSTOM.x; }
float blob(vec2 p, vec2 c, vec2 r) { return 1.0 - smoothstep(0.72, 1.0, length((p - c) / r)); }
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float sole = blob(p, vec2(0.0, 0.30), vec2(0.80, 0.70));
	float heel = blob(p, vec2(0.0, -0.56), vec2(0.60, 0.42));
	float arch = blob(p, vec2(0.0, -0.2), vec2(0.42, 0.45)) * 0.8;
	float shape = max(max(sole, heel), arch);
	ALBEDO = vec3(0.60, 0.68, 0.80);
	ALPHA = shape * 0.34 * smoothstep(0.0, 0.45, wet);
}
