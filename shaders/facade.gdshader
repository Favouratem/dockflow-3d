// Building facade: a grid of windows in world space, one row per floor, so any box of any size
// becomes a building without UVs or extra geometry. Works on MultiMesh instances.
//   curtain = 1: a glass tower (BIZCORP): glass everywhere with thin mullions.
//   wall_tex: optional texture (brick) tiled over the wall, tinted by wall_color.
shader_type spatial;
render_mode cull_back;

uniform vec4 wall_color : source_color = vec4(0.86, 0.82, 0.74, 1.0);
uniform sampler2D wall_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform float tex_scale = 0.33;  // texture repeats per metre
uniform vec4 glass_color : source_color = vec4(0.22, 0.38, 0.56, 1.0);
uniform vec4 sky_color : source_color = vec4(0.62, 0.78, 0.94, 1.0);
uniform vec4 frame_color : source_color = vec4(0.94, 0.94, 0.92, 1.0);
uniform float floor_height = 3.6;
uniform float bay_width = 3.2;
uniform float curtain = 0.0;
uniform float shop_floor = 1.0;  // 1: tall shop windows on the ground floor
global uniform float night;  // 0 by day .. 1 at night: lit rooms glow (WeatherView, NightLights)

varying vec3 world_pos;
varying vec3 world_normal;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n = world_normal;
	if (abs(n.y) > 0.5) {  // roof and underside: plain
		ALBEDO = wall_color.rgb * 0.8;
		ROUGHNESS = 0.9;
	} else {
		float u = abs(n.x) > 0.5 ? world_pos.z : world_pos.x;
		vec2 cell = vec2(u / bay_width, world_pos.y / floor_height);
		vec2 f = fract(cell);
		float storey = floor(cell.y);
		vec2 size = curtain > 0.5 ? vec2(0.94, 0.86) : vec2(0.62, 0.5);
		vec2 centre = vec2(0.5, curtain > 0.5 ? 0.5 : 0.56);
		if (storey < 1.0 && shop_floor > 0.5 && curtain < 0.5) {
			size = vec2(0.84, 0.62);
			centre.y = 0.42;
		}
		vec2 d = abs(f - centre) - size * 0.5;
		float window = step(max(d.x, d.y), 0.0);
		float frame = step(max(d.x, d.y), 0.06 / bay_width) * (1.0 - window);
		vec3 wall = wall_color.rgb * texture(wall_tex, vec2(u, world_pos.y) * tex_scale).rgb;
		wall *= mix(0.72, 1.0, clamp(world_pos.y / 2.5, 0.0, 1.0));  // darker at the foot
		// Glass: dark below, sky reflected higher up the pane; a few panes catch the sun.
		float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
		vec3 glass = mix(glass_color.rgb, sky_color.rgb, clamp(f.y * 0.6 + fresnel * 0.5, 0.0, 1.0));
		float r = hash(floor(cell) + floor(u / 400.0));
		glass *= 0.85 + 0.3 * r;
		glass = mix(glass, vec3(1.0, 0.86, 0.6), step(0.93, r) * 0.45);  // warm, lit rooms
		glass *= 1.0 - 0.75 * night;  // no sky to reflect after dark
		float lit = step(0.58, hash(floor(cell) * 1.7 + 3.1));  // rooms with the lights on
		EMISSION = vec3(1.0, 0.8, 0.52) * window * lit * night * 1.8;
		vec3 colour = mix(wall, glass, window);
		colour = mix(colour, frame_color.rgb, frame * (curtain > 0.5 ? 0.6 : 0.85));
		ALBEDO = colour;
		ROUGHNESS = mix(0.88, 0.08, window);
		METALLIC = window * 0.35;
		SPECULAR = mix(0.4, 0.7, window);
	}
}
