shader_type spatial;
// Bardage à clin des pavillons : planches horizontales (rainure sombre tous les 20 cm), teinte légèrement
// irrégulière. Tout se calcule à partir de la position monde : rien ne bouge quand les maillages sont fusionnés.

uniform vec3 albedo : source_color = vec3(0.62, 0.56, 0.47);
uniform float board = 0.2;

varying vec3 wpos;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float f = fract(wpos.y / board);
	float row = floor(wpos.y / board);
	// ombre sous le recouvrement de la planche du dessus, puis la planche s'éclaircit vers le bas
	float groove = smoothstep(0.0, 0.12, f);
	float shade = mix(0.72, 1.0, groove) * (0.96 + 0.04 * f);
	float tint = 0.95 + 0.08 * hash12(vec2(row, floor((wpos.x + wpos.z) * 0.5)));
	ALBEDO = albedo * shade * tint;
	ROUGHNESS = 0.9;
	// la planche penche un peu : la normale suit (relief sans géométrie)
	NORMAL = normalize(NORMAL + VIEW_MATRIX[1].xyz * (0.25 * (1.0 - groove) - 0.06));
}
