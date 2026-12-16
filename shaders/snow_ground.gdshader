shader_type spatial;
// Neige qui renvoie la lumière : diffus enveloppant (la neige diffuse sous la surface), reflet doux
// vers les lampadaires, paillettes de cristaux qui scintillent quand on bouge, et sur la chaussée
// des ornières tassées plus lisses et plus brillantes.

uniform vec3 albedo : source_color = vec3(0.93, 0.95, 0.98);
uniform float sheen = 0.22;              // reflet doux (neige tassée)
uniform float sheen_power = 10.0;
uniform float sparkle = 3.5;             // intensité des paillettes
uniform float sparkle_density = 0.05;    // proportion de cristaux
uniform float fill = 0.0;                // lueur froide (clair de lune diffus) ajoutée à la neige
uniform vec3 fill_color : source_color = vec3(0.6, 0.7, 0.95);
uniform bool ruts = false;               // ornières de la chaussée
uniform float pitch = 52.0;              // écart entre deux rues

varying vec3 wpos;
varying vec3 glint_n;
varying float glint;
varying float ice;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

vec3 hash32(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yxz + 33.33);
	return fract((p3.xxy + p3.yzz) * p3.zyx);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x),
			mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x), u.y);
}

float rut(float d) {
	float a = 1.0 - smoothstep(0.16, 0.34, abs(d - 1.6));
	float b = 1.0 - smoothstep(0.16, 0.34, abs(d - 3.2));
	return max(a, b);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz;
	float n = vnoise(p * 0.35) * 0.6 + vnoise(p * 1.9) * 0.4;
	vec3 col = albedo * (0.92 + 0.08 * n);
	ice = 0.0;
	if (ruts) {
		vec2 m = mod(p, pitch);
		vec2 d = min(m, vec2(pitch) - m);            // distance aux axes des rues
		float wob = (vnoise(p * 0.13) - 0.5) * 0.5;
		float r = max(rut(d.x + wob), rut(d.y - wob));
		r *= 0.75 + 0.25 * vnoise(p * 0.8);
		ice = r;
		col = mix(col, col * vec3(0.8, 0.83, 0.88), r);
	}
	ALBEDO = col;
	ROUGHNESS = mix(0.85, 0.35, ice);
	EMISSION = col * fill_color * fill;
	// cristaux : une cellule de ~3 cm sur vingt a une facette orientée au hasard
	vec2 cell = floor(p * 30.0);
	float h = hash12(cell + 17.0);
	float dist = length(VERTEX);
	glint = step(1.0 - sparkle_density, h) * (1.0 - smoothstep(10.0, 26.0, dist));
	glint_n = normalize(NORMAL + (hash32(cell) - 0.5) * 1.3);
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float wrap = clamp((ndl + 0.25) / 1.25, 0.0, 1.0);
	DIFFUSE_LIGHT += wrap * ATTENUATION * LIGHT_COLOR / PI;
	vec3 H = normalize(VIEW + LIGHT);
	float nh = clamp(dot(NORMAL, H), 0.0, 1.0);
	float sp = pow(nh, mix(sheen_power, sheen_power * 4.0, ice)) * (sheen + ice * 0.5);
	float g = smoothstep(0.975, 0.995, dot(glint_n, H)) * glint * sparkle;
	SPECULAR_LIGHT += (sp + g) * ATTENUATION * LIGHT_COLOR * clamp(ndl * 4.0, 0.0, 1.0) / PI;
}
