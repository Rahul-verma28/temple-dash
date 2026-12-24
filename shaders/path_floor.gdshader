shader_type spatial;
// Walkway flagstones with the wear an old path really has: moss in the grout and dirt drifting in
// from the rails, a contact shadow at the foot of each rail, faint polish where feet keep landing
// in each lane, and large-scale colour drift so the texture repeat does not show.
// UV2 = (metres across the path, metres along the segment relative to its end).
render_mode blend_mix, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D stone_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_arm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec3 tint = vec3(1.0, 0.96, 0.91);
uniform vec3 moss_color : source_color = vec3(0.15, 0.19, 0.08);
uniform vec3 dirt_color : source_color = vec3(0.30, 0.24, 0.18);
uniform float half_width = 3.1;
uniform float lane_width = 2.0;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 col = texture(stone_albedo, UV).rgb;
	vec3 arm = texture(stone_arm, UV).rgb;
	float big = texture(noise_tex, wpos.xz * 0.03).r;
	float mid = texture(noise_tex, wpos.xz * 0.15 + vec2(0.37, 0.11)).r;
	float fine = texture(noise_tex, wpos.xz * 0.9 + vec2(0.71, 0.53)).r;
	col *= tint * mix(0.8, 1.12, big);

	float dx = abs(UV2.x);
	float corner = smoothstep(-half_width - 0.4, -half_width + 0.8, UV2.y);
	float near_rail = (1.0 - corner);
	// 0 in the open path, 1 at the rail; ragged edge from noise.
	float edge = smoothstep(half_width - 1.3, half_width - 0.05, dx + (mid - 0.5) * 1.3) * near_rail;
	float patch = smoothstep(0.38, 0.68, mid * 0.7 + fine * 0.5);
	// Grout = the dark cavities of the stone. Moss lives there first, then spreads onto stone.
	float lum = dot(col, vec3(0.3, 0.55, 0.15));
	float grout = 1.0 - smoothstep(0.16, 0.34, lum * arm.r);
	float moss = clamp(edge * (grout * 1.2 + edge * edge * 0.6) * patch * 1.4, 0.0, 0.92);
	moss = max(moss, grout * 0.22 * smoothstep(0.55, 0.8, mid));   // a little in the middle too
	float dirt = edge * 0.6 * mix(0.5, 1.0, fine) * (1.0 - patch * 0.5);
	col = mix(col, dirt_color * mix(0.8, 1.15, big), dirt);
	col = mix(col, moss_color * mix(0.6, 1.25, fine) * mix(0.8, 1.1, big), moss);

	// Feet land on the centre of each lane: slightly paler, smoother stone there.
	float lane_d = abs(UV2.x - round(UV2.x / lane_width) * lane_width);
	float wear = (1.0 - smoothstep(0.15, 0.75, lane_d)) * (1.0 - edge);
	col *= 1.0 + wear * 0.07;

	// Contact shadow where the floor meets the rail.
	col *= 1.0 - 0.5 * smoothstep(half_width - 0.5, half_width, dx) * near_rail;

	ALBEDO = col;
	NORMAL_MAP = texture(stone_normal, UV).rgb;
	NORMAL_MAP_DEPTH = mix(1.4, 0.6, moss);
	AO = arm.r;
	AO_LIGHT_AFFECT = 0.5;
	ROUGHNESS = clamp(mix(arm.g, 0.97, moss) - wear * 0.18, 0.0, 1.0);
	METALLIC = 0.0;
	SPECULAR = 0.4;
}
