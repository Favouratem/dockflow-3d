shader_type canvas_item;
// The fleet dashboard's live view as a hand-tinted print in an old illustrated paper: the picture's
// light turned into ink on paper, diagonal hatching in the shadows, a fine grain, and a wash of its
// own colours on top, as a colourist would tint an engraving.

uniform vec3 paper : source_color = vec3(0.93, 0.88, 0.77);
uniform vec3 ink : source_color = vec3(0.15, 0.12, 0.10);
uniform float tint = 0.38;  // how much of the picture's own colour shows through
uniform float hatch = 0.22;  // how dark the hatching in the shadows is

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float light = dot(c.rgb, vec3(0.299, 0.587, 0.114));
	light = smoothstep(0.04, 0.92, light);
	vec3 tone = mix(ink, paper, light);
	// Two directions of hatching: one in the half tones, both in the deep shadows.
	float a = step(0.55, fract((FRAGCOORD.x - FRAGCOORD.y) / 3.2));
	float b = step(0.55, fract((FRAGCOORD.x + FRAGCOORD.y) / 3.2));
	float shade = a * smoothstep(0.75, 0.35, light) + b * smoothstep(0.4, 0.1, light);
	tone *= 1.0 - hatch * clamp(shade, 0.0, 1.0);
	// The colourist's wash, muted towards the paper.
	vec3 wash = mix(c.rgb, paper, 0.35) * tone / max(paper, vec3(0.01));
	tone = mix(tone, wash, tint);
	tone *= 0.96 + 0.08 * hash(floor(FRAGCOORD.xy));
	COLOR = vec4(tone, 1.0);
}
