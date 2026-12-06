// Tree crowns: sway in the wind, higher parts more, and each tree a slightly different green,
// taken from its position, so a MultiMesh of one crown still looks like a varied park.
shader_type spatial;
render_mode cull_back;

uniform vec4 colour : source_color = vec4(0.36, 0.62, 0.22, 1.0);
uniform vec4 colour_b : source_color = vec4(0.5, 0.72, 0.24, 1.0);
uniform float sway = 0.12;  // metres at the top of the crown

varying float shade;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float h = hash(origin.xz);
	float height = max(VERTEX.y, 0.0);
	float t = TIME * 1.3 + h * 6.28;
	VERTEX.x += sin(t) * sway * height * 0.25;
	VERTEX.z += cos(t * 0.8) * sway * height * 0.18;
	shade = h;
}

void fragment() {
	vec3 c = mix(colour.rgb, colour_b.rgb, shade);
	// Faceted crowns: lighter where the face looks up, like the reference's stylised trees.
	float up = clamp(dot(NORMAL, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz), 0.0, 1.0);
	ALBEDO = c * (0.85 + 0.3 * up);
	ROUGHNESS = 0.8;
	SPECULAR = 0.25;
}
