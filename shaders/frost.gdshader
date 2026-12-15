shader_type spatial;
// Givre sur le pare-brise (côté extérieur) : fleurs de glace laiteuses. Il fond d'abord en bas,
// devant les bouches de dégivrage, et la zone dégagée remonte en s'élargissant.
render_mode cull_disabled, depth_draw_never, shadows_disabled, specular_schlick_ggx;

uniform float ice = 1.0;
uniform vec2 surface_size = vec2(1.66, 0.8);
uniform sampler2D noise_tex : filter_linear, repeat_enable;
uniform float self_lit = 0.06;
uniform vec2 vent_a = vec2(0.3, 1.04);   // bouches de dégivrage (UV ; y = 1 en bas de la vitre)
uniform vec2 vent_b = vec2(0.7, 1.04);

void fragment() {
	vec2 p = UV * surface_size;
	float n = texture(noise_tex, p * 0.9 + vec2(0.21, 0.63)).r;
	float fine = texture(noise_tex, p * 7.0).r;
	float ferns = texture(noise_tex, vec2(p.x * 3.0 + p.y * 1.7, p.y * 9.0 - p.x * 2.0)).r;
	// distance au front de fonte : depuis le bas et depuis chaque bouche
	float bottom = (1.0 - UV.y) * 0.9;
	float va = length((UV - vent_a) * vec2(1.0, 1.6));
	float vb = length((UV - vent_b) * vec2(1.0, 1.6));
	float front = min(bottom, min(va, vb) * 0.8) + (n - 0.5) * 0.22;
	float progress = (1.0 - ice) * 1.25 - 0.12;
	float frozen = smoothstep(progress - 0.05, progress + 0.07, front);
	// bord de fonte : film d'eau plus transparent
	float wet = smoothstep(progress - 0.05, progress + 0.2, front) * (1.0 - smoothstep(progress + 0.2, progress + 0.35, front));
	float crystals = smoothstep(0.42, 0.78, ferns) * 0.6 + smoothstep(0.5, 0.9, fine) * 0.4;
	vec3 col = mix(vec3(0.62, 0.7, 0.8), vec3(0.93, 0.97, 1.0), crystals);
	ALBEDO = col;
	ROUGHNESS = mix(0.5, 0.15, crystals);
	SPECULAR = 0.6;
	EMISSION = col * self_lit;
	ALPHA = frozen * (0.78 + 0.2 * crystals) * (1.0 - wet * 0.45) * step(0.001, ice);
}
