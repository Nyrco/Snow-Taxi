shader_type spatial;
// Couche de neige posée sur une vitre ou le capot. coverage : 0 = propre, 1 = recouvert.
// Sur le pare-brise : zone balayée en arc par deux balais modernes (montage tandem),
// et flocons isolés qui se posent, fondent, ou partent d'un coup de balai (windshield_flakes.gd).
render_mode cull_disabled, depth_draw_opaque, specular_disabled;

uniform float coverage = 0.0;
uniform float wiped_coverage = 0.0;
uniform bool use_wiper_mask = false;
uniform vec2 surface_size = vec2(1.66, 0.8);   // en mètres
// essuie-glaces : pivot (m, depuis le centre de la vitre, y vers le haut) et (r_in, r_out, a0, a1)
uniform vec2 pivot_a = vec2(-0.5, -0.3);
uniform vec2 pivot_b = vec2(0.17, -0.3);
uniform vec4 blade_a = vec4(0.13, 0.74, 0.1, 1.95);
uniform vec4 blade_b = vec4(0.11, 0.66, 0.03, 1.95);
uniform float self_lit = 0.25;
uniform vec3 snow_color : source_color = vec3(0.55, 0.58, 0.66);
uniform sampler2D noise_tex : filter_linear, repeat_enable;
// flocons isolés
uniform bool use_flakes = false;
uniform float flake_clock = 0.0;
uniform float flake_density = 0.0;
uniform float flake_melt = 0.0;
uniform float wipe_reach = 1.0;   // fraction de course déjà balayée depuis la mise en marche
uniform sampler2D wipe_tex : filter_nearest, repeat_disable;

const float CELL = 0.034;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// distance signée (m) à l'intérieur de la zone balayée par un balai (> 0 dedans).
// t : fraction de course du balai à cet endroit.
float sweep_inside(vec2 p, vec2 pivot, vec4 blade, out float t) {
	vec2 d = p - pivot;
	float r = length(d);
	float ang = atan(d.y, d.x);
	t = clamp((ang - blade.z) / (blade.w - blade.z), 0.0, 1.0);
	float radial = min(r - blade.x, blade.y - r);
	float angular = min(ang - blade.z, blade.w - ang) * r;
	return min(radial, angular);
}

// heure neige du dernier passage du balai `row` à la fraction t
float wiped_at(float t, float row) {
	return texture(wipe_tex, vec2((floor(t * 63.0 + 0.5) + 0.5) / 64.0, (row + 0.5) / 2.0)).r;
}

// Une couche de flocons isolés : une case reçoit un flocon à chaque « période » (en heure neige),
// qui reste blanc environ 60 % de sa vie puis fond en goutte. Renvoie l'opacité ; w = 1 neige, 0.6 goutte.
float flake_layer(vec2 P, vec2 off, float salt, out float w) {
	w = 0.0;
	vec2 Ps = P + off;                  // repère de la couche (grille décalée)
	vec2 cell = floor(Ps / CELL);
	vec2 cid = cell + salt;
	float h1 = hash12(cid);
	float h2 = hash12(cid + 71.3);
	float period = 7.0 + 5.0 * h1;
	float k = floor(flake_clock / period + h2);
	float spawn = (k - h2) * period;
	float age = (flake_clock - spawn) / period;   // 0..1
	vec2 ck = cid + k * vec2(17.31, 5.17);
	float hk = hash12(ck);
	float present = smoothstep(hk - 0.04, hk, flake_density);
	vec2 center = (cell + 0.28 + 0.44 * vec2(hash12(ck + 3.7), hash12(ck + 9.1))) * CELL;
	vec2 center_glass = center - off;   // pour savoir si un balai est passé dessus
	float ta, tb;
	if (sweep_inside(center_glass, pivot_a, blade_a, ta) > 0.0 && spawn < wiped_at(ta, 0.0)) {
		present = 0.0;
	}
	if (sweep_inside(center_glass, pivot_b, blade_b, tb) > 0.0 && spawn < wiped_at(tb, 1.0)) {
		present = 0.0;
	}
	if (present <= 0.0) {
		return 0.0;
	}
	float hs = hash12(ck + 1.9);
	// tailles variées : beaucoup de petits flocons, quelques gros amas
	float rad = 0.0025 + 0.008 * hs * hs;
	// fonte : blanc longtemps, puis le flocon rétrécit, devient une goutte et s'évapore
	float solid_end = 0.6 - 0.35 * flake_melt;
	float m = smoothstep(solid_end, 1.0, age);
	vec2 d = Ps - center;
	float r = length(d);
	float ang = atan(d.y, d.x);
	// contour duveteux irrégulier (cristaux emmêlés), propre à chaque flocon
	float rough = 0.82 + 0.08 * sin(2.0 * ang + hs * 40.0) + 0.07 * sin(5.0 * ang + hs * 17.0)
		+ 0.06 * sin(11.0 * ang + hs * 7.0);
	float rs = rad * rough * (1.0 - 0.5 * m);
	float body = 1.0 - smoothstep(rs * 0.45, rs, r);
	float snow_a = body * (0.55 + 0.4 * body) * (1.0 - smoothstep(0.2, 0.6, m));
	// en fondant : petite goutte transparente avec un reflet
	float rd = rad * 0.6;
	float glint = 1.0 - smoothstep(0.0, rd * 0.35, length(d - vec2(-0.3, 0.3) * rd));
	float drop_a = ((1.0 - smoothstep(rd * 0.7, rd, r)) * 0.14 + glint * 0.45)
		* smoothstep(0.15, 0.45, m) * (1.0 - smoothstep(0.75, 1.0, m));
	float land = smoothstep(0.0, 0.006, age);
	float fa = max(snow_a, drop_a) * present * land;
	w = snow_a > drop_a ? 1.0 : 0.6;
	return fa;
}

void fragment() {
	vec2 P = vec2((UV.x - 0.5) * surface_size.x, (0.5 - UV.y) * surface_size.y);
	float n = texture(noise_tex, UV * surface_size * 0.7).r;
	float cov = coverage;
	if (use_wiper_mask) {
		float ta, tb;
		// bord de la zone balayée irrégulier : la neige repoussée ne fait pas un trait parfait
		float edge = (n - 0.5) * 0.04;
		float ia = sweep_inside(P, pivot_a, blade_a, ta);
		float ib = sweep_inside(P, pivot_b, blade_b, tb);
		float ins = max(ia, ib);
		bool reached = (ia > edge && ta <= wipe_reach + 0.01) || (ib > edge && tb <= wipe_reach + 0.01);
		if (ins > edge && reached) {
			cov = wiped_coverage;
		} else if (ins > edge - 0.03 && ins <= edge) {
			cov = min(1.0, cov * 1.25);   // bourrelet de neige poussée au bout de la course
		}
	}
	// la neige s'amasse d'abord en bas de la vitre
	float t = cov * 1.5 - 0.35 + (UV.y - 0.5) * 0.4 * cov;
	float a = smoothstep(n - 0.06, n + 0.06, t);
	vec3 col = snow_color;
	float flake_w = 0.0;   // > 0 : ce pixel est un flocon isolé (blanc, il capte la lumière de la rue)

	if (use_flakes && flake_density > 0.001) {
		// deux couches décalées : plus de flocons à la fois, chacun reste longtemps sur la vitre
		float w0, w1;
		float f0 = flake_layer(P, vec2(0.0), 0.0, w0);
		float f1 = flake_layer(P, vec2(CELL * 0.5), 41.7, w1);
		if (f1 > f0) {
			f0 = f1;
			w0 = w1;
		}
		if (f0 > a) {
			flake_w = w0;
			a = f0;
		}
	}
	if (a < 0.01) {
		discard;
	}
	float emit = self_lit;
	if (flake_w > 0.0) {
		// peu sensible à l'éclairage chaud de l'habitacle : le flocon reste blanc bleuté
		col = vec3(0.85, 0.89, 0.97);
		emit = 0.5 * flake_w;
		ALBEDO = col * 0.25;
	} else {
		ALBEDO = col;
	}
	EMISSION = col * emit;
	ROUGHNESS = 1.0;
	ALPHA = a * 0.98;
}
