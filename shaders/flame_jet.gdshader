shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;

// Flame jet: soft-edged cone with scrolling noise, hot core fading to red at the edges.
uniform vec3 col_hot : source_color = vec3(1.0, 0.85, 0.45);
uniform vec3 col_mid : source_color = vec3(1.0, 0.55, 0.1);
uniform vec3 col_cool : source_color = vec3(0.85, 0.12, 0.02);
uniform float flow = 9.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void fragment() {
	float edge = abs(dot(NORMAL, VIEW));
	vec2 uv = UV;
	float n = noise(vec2(uv.x * 7.0, uv.y * 6.0 + TIME * flow)) * 0.6
		+ noise(vec2(uv.x * 11.0, uv.y * 9.0 + TIME * flow * 1.7)) * 0.4;
	// Fade the thin tip and the nozzle end a little.
	float along = smoothstep(0.0, 0.12, uv.y) * smoothstep(1.0, 0.85, uv.y);
	float heat = clamp(edge * 1.25 - 0.2 + (n - 0.5) * 0.8, 0.0, 1.0) * mix(0.75, 1.0, along);
	vec3 c = mix(col_cool, col_mid, smoothstep(0.1, 0.5, heat));
	c = mix(c, col_hot, smoothstep(0.55, 0.92, heat));
	ALBEDO = c * 1.3;
	// Fade out right in front of the camera so sliding under the jets doesn't fill the screen.
	float near = smoothstep(3.0, 6.5, length(VERTEX));
	ALPHA = smoothstep(0.03, 0.35, heat) * near;
}
