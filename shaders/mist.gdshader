shader_type spatial;
// Buée à l'intérieur d'une vitre : gagne d'abord les bords, voile laiteux irrégulier.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform float mist = 0.0;
uniform vec2 surface_size = vec2(1.66, 0.8);
uniform sampler2D noise_tex : filter_linear, repeat_enable;
uniform vec3 tint : source_color = vec3(0.32, 0.34, 0.38);

void fragment() {
	float n = texture(noise_tex, UV * surface_size * 1.3 + vec2(0.37, 0.11)).r;
	vec2 e = min(UV, 1.0 - UV) * surface_size;
	float edge = 1.0 - smoothstep(0.0, 0.3, min(e.x, e.y));
	float m = clamp(mist * 1.3 - 0.15 + edge * 0.35 * mist + (n - 0.5) * 0.35 * mist, 0.0, 1.0);
	ALBEDO = tint;
	ALPHA = m * 0.82;
}
