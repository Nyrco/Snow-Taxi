shader_type spatial;
// Couche de neige posée sur une vitre ou le capot. coverage : 0 = propre, 1 = recouvert.
render_mode cull_disabled, depth_draw_opaque, specular_disabled;

uniform float coverage = 0.0;
uniform float wiped_coverage = 0.0;
uniform bool use_wiper_mask = false;
uniform vec2 surface_size = vec2(1.66, 0.8);   // en mètres
uniform vec2 pivot_a = vec2(0.08, 0.8);        // axes des essuie-glaces (UV)
uniform vec2 pivot_b = vec2(0.53, 0.8);
uniform float wiper_len = 0.62;
uniform float self_lit = 0.25;
uniform vec3 snow_color : source_color = vec3(0.55, 0.58, 0.66);
uniform sampler2D noise_tex : filter_linear, repeat_enable;

float swept(vec2 uv, vec2 pivot) {
	vec2 p = (uv - pivot) * surface_size;
	float ang = atan(-p.y, p.x);
	return (length(p) < wiper_len && ang > -0.05 && ang < 1.65) ? 1.0 : 0.0;
}

void fragment() {
	float cov = coverage;
	if (use_wiper_mask && max(swept(UV, pivot_a), swept(UV, pivot_b)) > 0.5) {
		cov = wiped_coverage;
	}
	float n = texture(noise_tex, UV * surface_size * 0.7).r;
	// la neige s'amasse d'abord en bas de la vitre
	float t = cov * 1.5 - 0.35 + (UV.y - 0.5) * 0.4 * cov;
	float a = smoothstep(n - 0.06, n + 0.06, t);
	if (a < 0.01) {
		discard;
	}
	ALBEDO = snow_color;
	EMISSION = snow_color * self_lit;
	ROUGHNESS = 1.0;
	ALPHA = a * 0.98;
}
