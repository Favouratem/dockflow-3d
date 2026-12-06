// Grass ground: a grass texture tiled in world space, with a second, much larger sampling of it
// and a soft tint wash to break up the repeats seen from high above.
shader_type spatial;
render_mode cull_back;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 dry_tint : source_color = vec4(1.08, 1.02, 0.78, 1.0);
uniform float scale = 0.12;  // repeats per metre
uniform float normal_depth = 0.35;
uniform vec4 flat_colour : source_color = vec4(0.5, 0.78, 0.3, 1.0);  // the reference's bright lawn
uniform float flat_mix = 0.7;
uniform float snow = 0.0;  // 0 .. 1: snow lying on the grass (WeatherView)

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = world_pos.xz * scale;
	vec3 near = texture(albedo_tex, uv).rgb;
	vec3 far = texture(albedo_tex, uv * 0.071 + 0.37).rgb;
	float wash = smoothstep(0.3, 0.7, texture(albedo_tex, world_pos.xz * 0.0013).g);
	vec3 c = near * mix(vec3(0.85), far * 1.6, 0.4);
	c = mix(c * tint.rgb, flat_colour.rgb * (0.9 + 0.2 * near.g), flat_mix);
	ALBEDO = c * mix(vec3(1.0), dry_tint.rgb, wash * 0.4);
	// Snow settles patchily first, then covers it all.
	float drift = smoothstep(0.25, 0.75, texture(albedo_tex, uv * 0.37 + 0.11).g + snow * 0.9 - 0.45);
	ALBEDO = mix(ALBEDO, vec3(0.93, 0.95, 0.98), clamp(snow * (0.55 + 0.45 * drift) * 1.15, 0.0, 1.0));
	NORMAL_MAP = texture(normal_tex, uv).rgb;
	NORMAL_MAP_DEPTH = normal_depth;
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
}
