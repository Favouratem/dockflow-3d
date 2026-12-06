// Lake water: two scrolling normal maps for ripples, deep-to-shallow colour, sky reflection at
// grazing angles and small sun glints.
shader_type spatial;
render_mode cull_back;

uniform vec4 deep : source_color = vec4(0.1, 0.4, 0.66, 1.0);
uniform vec4 shallow : source_color = vec4(0.24, 0.66, 0.82, 1.0);
uniform vec4 sky : source_color = vec4(0.7, 0.84, 0.96, 1.0);
uniform sampler2D ripples_a : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D ripples_b : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float scale = 0.03;  // ripples per metre
uniform float speed = 0.02;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = world_pos.xz * scale;
	vec3 a = texture(ripples_a, uv + TIME * speed * vec2(1.0, 0.35)).rgb;
	vec3 b = texture(ripples_b, uv * 1.9 - TIME * speed * vec2(0.4, 1.0)).rgb;
	NORMAL_MAP = normalize(a + b - 1.0) * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 0.7;
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	float variation = texture(ripples_a, world_pos.xz * 0.004).r;
	vec3 colour = mix(deep.rgb, shallow.rgb, clamp(variation * 0.9, 0.0, 1.0));
	ALBEDO = mix(colour, sky.rgb, fresnel * 0.6);
	ROUGHNESS = 0.06;
	METALLIC = 0.1;
	SPECULAR = 0.75;
	EMISSION = vec3(1.0, 0.95, 0.8) * smoothstep(0.82, 0.9, a.r * b.g) * 0.6;
}
