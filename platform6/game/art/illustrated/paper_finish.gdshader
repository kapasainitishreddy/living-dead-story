shader_type canvas_item;
render_mode unshaded;
uniform sampler2D scene_texture : hint_screen_texture, filter_linear;
uniform float paper_strength = 0.003;
uniform float warmth = 0.06;
uniform bool smooth_edges = false;
const vec3 LUMA = vec3(0.299, 0.587, 0.114);
// Edge smoothing for software rendering, where multisampling is the costliest
// thing on screen. Blends along the edge only where contrast says there is one.
// Unfiltered neighbour reads: filtering these four cost more than the blend.
vec3 smoothed(sampler2D scene, vec2 uv, vec2 texel, ivec2 at, vec3 centre) {
	ivec2 last = textureSize(scene, 0) - 1;
	float nw = dot(texelFetch(scene, max(at + ivec2(-1, -1), ivec2(0)), 0).rgb, LUMA);
	float ne = dot(texelFetch(scene, clamp(at + ivec2(1, -1), ivec2(0), last), 0).rgb, LUMA);
	float sw = dot(texelFetch(scene, clamp(at + ivec2(-1, 1), ivec2(0), last), 0).rgb, LUMA);
	float se = dot(texelFetch(scene, min(at + ivec2(1, 1), last), 0).rgb, LUMA);
	float here = dot(centre, LUMA);
	float low = min(here, min(min(nw, ne), min(sw, se)));
	float high = max(here, max(max(nw, ne), max(sw, se)));
	if (high - low < max(0.045, high * 0.125)) return centre;
	vec2 along = vec2(-((nw + ne) - (sw + se)), (nw + sw) - (ne + se));
	float ease = max((nw + ne + sw + se) * 0.03125, 0.0078125);
	along = clamp(along / (min(abs(along.x), abs(along.y)) + ease), -6.0, 6.0) * texel;
	vec3 near = 0.5 * (textureLod(scene, uv - along * 0.1667, 0.0).rgb + textureLod(scene, uv + along * 0.1667, 0.0).rgb);
	vec3 far = near * 0.5 + 0.25 * (textureLod(scene, uv - along * 0.5, 0.0).rgb + textureLod(scene, uv + along * 0.5, 0.0).rgb);
	float value = dot(far, LUMA);
	return (value < low || value > high) ? near : far;
}
void fragment() {
	ivec2 at = ivec2(SCREEN_UV / SCREEN_PIXEL_SIZE);
	vec3 original = texelFetch(scene_texture, at, 0).rgb;
	if (smooth_edges) original = smoothed(scene_texture, SCREEN_UV, SCREEN_PIXEL_SIZE, at, original);
	float value = dot(original, vec3(0.2126, 0.7152, 0.0722));
	float shadow = 1.0 - smoothstep(0.10, 0.48, value);
	vec3 cool = original * vec3(0.94, 0.96, 1.06) + vec3(0.006, 0.004, 0.010);
	vec3 colour = mix(original, cool, shadow * 0.22);
	colour = mix(colour, colour * vec3(1.035, 1.012, 0.966), warmth);
	// Fixed paper grain: no temporal noise, camera shake or animation.
	vec2 pixel = floor(SCREEN_UV / SCREEN_PIXEL_SIZE);
	float grain = fract(sin(dot(pixel, vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
	COLOR = vec4(clamp(colour + grain * paper_strength, 0.0, 1.0), 1.0);
}
