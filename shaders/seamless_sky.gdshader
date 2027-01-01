shader_type sky;

uniform sampler2D sky_texture : source_color, filter_linear;

void sky() {
	vec2 uv = vec2(atan(EYEDIR.x, EYEDIR.z) / TAU + 0.5, asin(clamp(EYEDIR.y, -1.0, 1.0)) / PI + 0.5);
	vec3 original = texture(sky_texture, uv).rgb;
	float edge_width = 0.018;
	float distance_to_edge = min(uv.x, 1.0 - uv.x);
	float seam_weight = 1.0 - smoothstep(0.0, edge_width, distance_to_edge);
	float edge_x = uv.x < 0.5 ? 0.0015 : 0.9985;
	vec3 left_edge = texture(sky_texture, vec2(0.0015, uv.y)).rgb;
	vec3 right_edge = texture(sky_texture, vec2(0.9985, uv.y)).rgb;
	vec3 seamless_edge = mix(left_edge, right_edge, 0.5);
	COLOR = mix(original, seamless_edge, seam_weight);
}
