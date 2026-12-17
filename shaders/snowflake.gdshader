shader_type spatial;
// Flocon. De loin : un point doux (étiré dans le sens du vent pendant les rafales).
// De près : un vrai flocon, différent pour chaque particule : étoile à six branches ramifiées,
// plaquette hexagonale ou amas duveteux de cristaux, qui tournoie doucement en tombant.
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;

uniform vec4 color : source_color = vec4(0.92, 0.94, 1.0, 1.0);
uniform vec3 fall_dir = vec3(0.0, -1.0, 0.0);   // direction de chute commune (vent)
uniform float stretch = 1.0;

varying float cam_dist;
varying flat float seed;
varying float spin;

float hash11(float n) {
	return fract(sin(n * 127.1 + 311.7) * 43758.5453);
}

void vertex() {
	vec3 pos = MODEL_MATRIX[3].xyz;
	vec3 axis = normalize(fall_dir);
	float s = length(MODEL_MATRIX[0].xyz);
	vec3 to_cam = CAMERA_POSITION_WORLD - pos;
	cam_dist = length(to_cam);
	vec3 side = cross(axis, to_cam / max(cam_dist, 0.001));
	side = length(side) < 0.001 ? vec3(1.0, 0.0, 0.0) : normalize(side);
	vec3 world = pos + side * VERTEX.x * s + axis * VERTEX.y * s * stretch;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
	seed = hash11(float(INSTANCE_ID) * 0.6180339 + s * 17.0);
	spin = seed * 6.2832 + TIME * (seed - 0.5) * 2.4;
}

// étoile à six branches avec ramifications (dendrite)
float dendrite(vec2 p, float sd) {
	float r = length(p);
	float a = atan(p.y, p.x);
	float fa = abs(mod(a + 0.5236, 1.0472) - 0.5236);   // replié sur une branche
	vec2 q = vec2(cos(fa), sin(fa)) * r;                // q.x le long de la branche
	// branches inégales (cassées, plus courtes) : jamais l'étoile parfaite des dessins
	float arm_id = floor((a + 0.5236) / 1.0472);
	float reach = (0.2 + sd * 0.12) * (0.6 + 0.45 * hash11(arm_id * 3.7 + sd * 19.0));
	float along = 1.0 - smoothstep(reach - 0.03, reach, q.x);
	float arm = (1.0 - smoothstep(0.008, 0.02, q.y)) * along;
	// rameaux à 60° qui partent de la branche, plus courts vers la pointe
	float pitch = 0.05 + sd * 0.025;
	float u = q.x - q.y * 0.57735;
	float k = floor(u / pitch);
	float bx = (k + 0.5) * pitch;
	float bd = abs(u - bx) * 0.866;
	float blen = (reach - bx) * (0.45 + 0.3 * hash11(k + sd * 31.0));
	float twig = (1.0 - smoothstep(0.006, 0.016, bd)) * step(0.03, bx)
		* (1.0 - smoothstep(blen * 0.8, blen, q.y / 0.866)) * along;
	float core = 1.0 - smoothstep(0.03, 0.05, r);
	return max(max(arm, twig), core);
}

// plaquette hexagonale à bords nets et nervures
float plate(vec2 p, float sd) {
	float r = length(p);
	float a = atan(p.y, p.x);
	float fa = abs(mod(a, 1.0472) - 0.5236);
	float hex = r * cos(fa);                            // distance « hexagonale »
	float R = 0.17 + sd * 0.08;
	float body = (1.0 - smoothstep(R - 0.015, R, hex)) * 0.55;
	float rim = (1.0 - smoothstep(0.008, 0.02, abs(hex - R * 0.62))) * step(hex, R) * 0.35;
	float fa2 = abs(mod(a + 0.5236, 1.0472) - 0.5236);
	float rib = (1.0 - smoothstep(0.004, 0.012, r * sin(fa2))) * step(hex, R) * 0.4;
	return clamp(body + rim + rib, 0.0, 1.0);
}

// amas de cristaux collés : contour irrégulier, duveteux
float clump(vec2 p, float sd) {
	float v = 0.0;
	for (int i = 0; i < 6; i++) {
		float fi = float(i);
		float ang = (fi + hash11(sd * 13.0 + fi)) * 1.0472;
		float d = (i == 0) ? 0.0 : 0.06 + 0.1 * hash11(sd * 7.0 + fi * 3.1);
		vec2 c = vec2(cos(ang), sin(ang)) * d;
		float rad = 0.05 + 0.07 * hash11(sd * 5.0 + fi * 1.7);
		vec2 lp = p - c;
		// petits cristaux qui dépassent du bord
		float la = atan(lp.y, lp.x) * 3.0 + fi;
		float spiky = rad * (0.75 + 0.35 * abs(sin(la + sd * 9.0)));
		v = max(v, 1.0 - smoothstep(spiky * 0.55, spiky, length(lp)));
	}
	return v * 0.85;
}

void fragment() {
	vec2 p = UV - vec2(0.5);
	float round_dot = 1.0 - smoothstep(0.2, 0.5, length(p));
	// détail visible seulement de près (de loin le flocon fait quelques pixels)
	float detail = 1.0 - smoothstep(2.5, 7.0, cam_dist);
	float a = round_dot;
	if (detail > 0.001) {
		float cs = cos(spin), sn = sin(spin);
		vec2 rp = mat2(vec2(cs, -sn), vec2(sn, cs)) * p;
		// vu un peu de biais en tombant : légère compression sur un axe
		rp.y /= 0.65 + 0.35 * abs(cos(spin * 0.7 + seed * 3.0));
		float shape;
		// la plupart des gros flocons sont des amas ; quelques cristaux isolés
		if (seed < 0.25) {
			shape = dendrite(rp, seed / 0.25);
		} else if (seed < 0.33) {
			shape = plate(rp, (seed - 0.25) / 0.08);
		} else {
			shape = clump(rp, seed);
		}
		// halo très léger : le flocon reste lumineux mais n'a plus de bord parfait
		shape = max(shape, (1.0 - smoothstep(0.0, 0.32, length(p))) * 0.12);
		// tout près de l'objectif (mise au point au loin), le flocon devient flou
		float blur = clamp((1.4 - cam_dist) / 0.9, 0.0, 1.0);
		shape = mix(shape, (1.0 - smoothstep(0.0, 0.34, length(p))) * 0.55, blur);
		a = mix(round_dot, shape, detail);
	}
	// les flocons collés à la caméra s'estompent au lieu de faire de grosses taches
	a *= smoothstep(0.35, 1.2, cam_dist);
	ALBEDO = color.rgb;
	ALPHA = a * color.a;
}
